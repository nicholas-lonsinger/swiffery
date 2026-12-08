import IndexStoreReader
import SourceFacts

/// Which imports of the first-party files the code does not need, by what the store records each file to name and what
/// the files write.
///
/// Only an import of a first-party Swift module is judged: the scan reads every source file of such a module, so it
/// knows what the module re-exports. An import of module M is used when the file names something M defines, or
/// something a module M re-exports with `@_exported import` defines, through first-party modules transitively, or one
/// of the modules that may declare a type or a conformance `RequiredImports` lists for the file, or something the
/// compiler looks up for the file's code by a name it does not write; an extension's members are defined by the module
/// that writes the extension.
struct ImportUse {
    /// An import, by file and by index in the file's facts.
    struct Site: Hashable {
        let file: FileID
        let index: Int
    }

    enum Verdict: Hashable {
        /// The file names something the module, or a module it re-exports, defines.
        case used
        /// The file needs it for nothing the store records, nothing the store cannot record could need it, and
        /// deleting it with every other unused import unloads no module from any compilation.
        case unused
        /// An `@_exported` import: part of the surface of the module that writes it.
        case reexport
        /// The file holds code no compilation compiled, in these clauses, which could use the module, or code the store
        /// cannot show needs no import, `blockers`; but for that code, the import is unused.
        case undecided(by: Set<ClauseID>, blockers: Set<Blocker>)
        case notJudged(Reason)
    }

    /// Why an import the file may need for nothing the store records is not judged, whatever the file's code.
    enum Reason: Hashable {
        /// A system, package or Clang module, or one compiled with a Clang module of its own name or a bridging
        /// header: the scan cannot read all it declares and re-exports.
        case notFirstParty
        /// The store records no compilation of the import: it is in a clause no compilation compiled.
        case notCompiled
        /// The file's own module, which the compiler ignores.
        case ownModule
        /// `@preconcurrency`, which can be needed for a diagnostic about a type the file uses without naming it.
        case preconcurrency
        /// The module or one it re-exports defines a type inside an extension of a type it does not define, so the
        /// store attributes the type's synthesized members to the extended type's module.
        case nestedType
        /// The module or one it re-exports declares an operator or a precedence group, whose uses the store does
        /// not record.
        case operatorDeclaration
        /// The module re-exports a module the scan cannot read, which the file does not import itself.
        case opaqueReexport
        /// Deleting it, with the other unused imports, unloads a module from a compilation that loads it: code can use
        /// a loaded module's extension members and conformances without importing it, and the store does not record
        /// that it does.
        case keepsModuleLoaded
    }

    /// The verdict on each import of each first-party file.
    let verdicts: [Site: Verdict]
    /// For each record, the module each import of its file that it compiled loads, by the import's index: the module
    /// the store records at the import's name, which a module alias makes another than the name written.
    let compiledImports: [[Int: String]]

    init(codebase: Codebase, loading: Loading) {
        let model = codebase.model
        let sources = loading.sources
        let uses = Uses(codebase, sources)
        compiledImports = loading.compiledImports
        let modules = Modules(model, sources, uses, loading)

        var verdicts: [Site: Verdict] = [:]
        for file in model.files.indices {
            let blockers = Self.blockers(in: file, codebase, sources, uses, modules, loading)
            let facts = codebase.files[file]
            let uncompiledCode = Set(
                facts.clauses.indices.filter { clause in
                    !facts.clauses[clause].holdsOnlyImports && !codebase.compiledClauses[file][clause]
                }.map { ClauseID(file: file, index: $0) })
            for (index, imported) in sources.facts[file].imports.enumerated() {
                let verdict = modules.verdict(
                    on: imported, loading: loading.importedModules[file][index], in: file, sources, uses)
                verdicts[Site(file: file, index: index)] =
                    verdict == .unused && !(uncompiledCode.isEmpty && blockers.isEmpty)
                    ? .undecided(by: uncompiledCode, blockers: blockers) : verdict
            }
        }
        // The imports a scan reports go all at once, and those it would report but for code it did not compile or
        // cannot judge go with them; marking against both sets at once would hold back a reported import for one that
        // is not reported.
        var unused = Set(verdicts.filter { $0.value == .unused }.keys)
        for site in loading.loaders(toKeep: unused) {
            verdicts[site] = .notJudged(.keepsModuleLoaded)
            unused.remove(site)
        }
        let undecided = Set(
            verdicts.filter {
                if case .undecided = $0.value { true } else { false }
            }.keys)
        for site in loading.loaders(toKeep: unused.union(undecided)) where undecided.contains(site) {
            verdicts[site] = .notJudged(.keepsModuleLoaded)
        }
        self.verdicts = verdicts
    }

    /// What the file's compiled code writes that could need any first-party import of it, and that the store does not
    /// show to need none.
    private static func blockers(
        in file: FileID, _ codebase: Codebase, _ sources: Sources, _ uses: Uses, _ modules: Modules,
        _ loading: Loading
    ) -> Set<Blocker> {
        let path = codebase.model.files[file].path
        var blockers = uses.unrecordedMembers[file].union(uses.unrecordedTypes[file])
        for declaration in codebase.files[file].declarations {
            for attribute in declaration.attributes
            where attribute.name == "main" && codebase.isCompiled(at: attribute.position, in: file) {
                blockers.insert(
                    Blocker(
                        place: PathPosition(path: path, attribute.range.lowerBound),
                        subject: "@main type '\(declaration.name)', whose 'main()' the store does not show the "
                            + "declarer of"))
            }
        }
        // Without `MemberImportVisibility` a member is visible wherever its module is loaded; any other declaration is
        // visible only where an import provides it.
        let loadable = loading.loadable(by: file)
        let provided = Set(sources.modules[file].map { modules.model.modules[$0] })
            .union(loading.importedModules[file].joined().flatMap(modules.provided(byName:)))
        for (use, naming) in uses.used[file] where naming.isCompiled {
            let seen = use.isMember ? loadable : provided
            if modules.read.isSuperset(of: use.definers),
                !use.definers.contains(where: { seen.contains(modules.model.modules[$0]) })
            {
                let declarers = use.definers.map { "'\(modules.model.modules[$0])'" }.sorted()
                    .joined(separator: " or ")
                blockers.insert(
                    Blocker(
                        place: PathPosition(path: path, naming.position),
                        subject: "'\(naming.name)' of \(declarers), until the file imports \(declarers)"))
            }
        }
        return blockers
    }
}

/// Every source file of the modules with a first-party file: the first-party files, by `FileID`, then the others,
/// such as generated ones.
struct Sources {
    let facts: [FileFacts]
    /// The modules each file is compiled into.
    let modules: [[ModuleID]]
    /// The file each record indexes; `nil` for a file of a module with no first-party file.
    let fileOfRecord: [FileID?]

    /// - Throws: `ScanError` when a source file of a module with first-party files cannot be read.
    init(_ model: StoreModel, _ firstPartyFacts: [FileFacts]) async throws {
        var otherFiles: [String: FileID] = [:]
        var modules = [Set<ModuleID>](repeating: [], count: model.files.count)
        var fileOfRecord: [FileID?] = []
        for record in model.records {
            var file = record.file
            if file == nil, record.names != nil {
                if let other = otherFiles[record.path] {
                    file = other
                } else {
                    file = modules.count
                    otherFiles[record.path] = modules.count
                    modules.append([])
                }
            }
            if let file {
                modules[file].formUnion(record.modules)
            }
            fileOfRecord.append(file)
        }
        let others = otherFiles.sorted { $0.value < $1.value }.map { path, _ in
            StoreModel.File(path: path, storedPath: path)
        }
        facts = firstPartyFacts + (try await SourceParsing.parse(others)).map(\.facts)
        self.modules = modules.map { $0.sorted() }
        self.fileOfRecord = fileOfRecord
    }
}

/// What each source file uses, as its records show and as the members it names where they record nothing, and the
/// modules that define each symbol.
private struct Uses {
    /// A declaration a file uses: the modules one of which defines it, and whether it is a member, which without
    /// `MemberImportVisibility` is visible wherever its module is loaded.
    struct Use: Hashable {
        let definers: Set<ModuleID>
        let isMember: Bool
    }

    /// Where a file names what it uses, and by what name.
    struct Naming: Comparable {
        /// Whether code this store compiled names it there, which orders such a naming first.
        let isCompiled: Bool
        let position: Position
        let name: String

        static func < (lhs: Naming, rhs: Naming) -> Bool {
            (lhs.isCompiled ? 0 : 1, lhs.position, lhs.name) < (rhs.isCompiled ? 0 : 1, rhs.position, rhs.name)
        }
    }

    /// For each symbol, the modules whose records define it.
    ///
    /// A symbol the compiler synthesizes is defined nowhere, and is taken to be defined by the module its USR names
    /// first, the module of the type it belongs to; a module is defined by itself.
    let definers: [[ModuleID]]
    /// For each file, what its records' occurrences name, and relate them to, outside its imports, the members it
    /// names where they record nothing, and what the compiler looks up for its code by a name it does not write; none
    /// that no module the store records defines. Each with its first naming.
    let used: [[Use: Naming]]
    /// For each first-party file, the types and conformances `RequiredImports` lists, by the modules one of which may
    /// declare each.
    let requiredModules: [Set<Set<ModuleID>>]
    /// For each first-party file, where its compiled code names a member where none of its records holds an
    /// occurrence, whose declaring modules `WrittenTypes` does not show.
    let unrecordedMembers: [Set<Blocker>]
    /// For each first-party file, what its compiled code declares whose type `RequiredImports` needs and does not read.
    let unrecordedTypes: [Set<Blocker>]

    init(_ codebase: Codebase, _ sources: Sources) {
        let model = codebase.model
        let moduleIDs = Dictionary(uniqueKeysWithValues: model.modules.enumerated().map { ($1, $0) })
        let definers = model.symbols.map { symbol in
            guard symbol.definingModules.isEmpty else {
                return symbol.definingModules
            }
            let module =
                symbol.info.kind == .module && symbol.info.usr == "c:@M@\(symbol.info.name)"
                ? symbol.info.name : symbol.info.swiftModule
            return module.flatMap { moduleIDs[$0] }.map { [$0] } ?? []
        }
        self.definers = definers
        let symbolUses = model.symbols.indices.map { symbol in
            definers[symbol].isEmpty ? nil : Use(definers: Set(definers[symbol]), isMember: model.isMember(symbol))
        }

        var used = [[Use: Naming]](repeating: [:], count: sources.facts.count)
        func use(_ use: Use, in file: FileID, _ naming: Naming) {
            if used[file][use].map({ naming < $0 }) ?? true {
                used[file][use] = naming
            }
        }
        func use(_ symbol: SymbolID, in file: FileID, at position: Position) {
            if let symbolUse = symbolUses[symbol] {
                // An accessor is named by its property's name.
                let named = model.symbols[symbol].isAccessor ? model.symbols[symbol].parent ?? symbol : symbol
                use(
                    symbolUse, in: file,
                    Naming(isCompiled: true, position: position, name: model.symbols[named].info.name))
            }
        }
        for (recordID, record) in model.records.enumerated() {
            guard let file = sources.fileOfRecord[recordID], let names = record.names else {
                continue
            }
            let imports = sources.facts[file].imports
            for (symbol, position) in names.related {
                use(symbol, in: file, at: position)
            }
            for (symbol, position) in names.unrelated where !imports.contains(where: { $0.range.contains(position) }) {
                use(symbol, in: file, at: position)
            }
        }
        for reference in codebase.compilerLookups {
            if let file = sources.fileOfRecord[reference.location.record] {
                use(reference.target, in: file, at: reference.location.position)
            }
        }

        let types = codebase.writtenTypes
        var unrecordedMembers = [Set<Blocker>](repeating: [], count: codebase.files.count)
        for file in codebase.files.indices {
            for member in codebase.files[file].memberNames where !types.isRecorded(member.position, in: file) {
                let isCompiled = codebase.isCompiled(at: member.position, in: file)
                switch types.declarers(of: member, in: file) {
                case .declarers(let declarers):
                    let modules = Set(declarers.flatMap { definers[$0] })
                    if !modules.isEmpty {
                        use(
                            Use(definers: modules, isMember: true), in: file,
                            Naming(isCompiled: isCompiled, position: member.position, name: member.name))
                    }
                case .unshown(let reason) where isCompiled:
                    unrecordedMembers[file].insert(
                        Blocker(
                            place: PathPosition(path: model.files[file].path, member.position),
                            subject: reason.subject(ofMember: member.name)))
                case .unshown:
                    break
                }
            }
        }
        let requiredImports = RequiredImports(codebase)
        self.used = used
        requiredModules = requiredImports.declaringModules
        self.unrecordedMembers = unrecordedMembers
        unrecordedTypes = requiredImports.unrecordedTypes
    }
}

extension UnshownDeclarers {
    /// What code that names `member`, where the store records nothing, for this reason, is, and what would let the
    /// scan judge the imports of its file.
    fileprivate func subject(ofMember member: String) -> String {
        switch self {
        case .dynamicMember: "member '\(member)' reached through a dynamic member subscript"
        case .differingDeclarations:
            "member '\(member)' of a value whose declaration differs between the compilations of its file"
        case .rebound: "member '\(member)' of a name an #if block may rebind"
        case .unrecordedBase: "member '\(member)' of a value named where the store records nothing"
        case .keyPathComponent: "member '\(member)' in a key path, where a dynamic member subscript may reach it"
        case .unreadClass: "member '\(member)' of a class the store does not show every superclass of"
        case .unshownType:
            "member '\(member)' named unqualified in a type the store shows no one struct, class, enum or actor at"
        case .unwrittenType: "member '\(member)' of a value whose type is not written, until the type is written"
        }
    }
}

/// What the scan knows of each module: whether it judges imports of it, what it re-exports, and what it declares that
/// the store records no use of.
private struct Modules {
    let model: StoreModel
    let ids: [String: ModuleID]
    /// The modules whose Swift files the scan reads: those with a first-party file.
    let read: Set<ModuleID>
    /// The modules whose imports are judged: those read, less those compiled with a Clang module or a bridging header.
    let judged: Set<ModuleID>
    /// For each module, the judged modules it re-exports, transitively, and the names of the other modules they
    /// re-export.
    let reexports: [(modules: Set<ModuleID>, opaque: Set<String>)]
    /// The modules that declare an operator or a precedence group.
    let declaringOperators: Set<ModuleID>
    /// The modules that define a type whose USR names another module first.
    let nestingTypes: Set<ModuleID>
    /// For each file, the modules each of its imports loads, as `Loading.importedModules`.
    let importedModules: [[Set<String>]]

    init(_ model: StoreModel, _ sources: Sources, _ uses: Uses, _ loading: Loading) {
        self.model = model
        importedModules = loading.importedModules
        let ids = Dictionary(uniqueKeysWithValues: model.modules.enumerated().map { ($1, $0) })
        self.ids = ids
        var files = [[FileID]](repeating: [], count: model.modules.count)
        for (file, modules) in sources.modules.enumerated() {
            for module in modules {
                files[module].append(file)
            }
        }
        read = Set(model.modules.indices.filter { files[$0].contains { $0 < model.files.count } })
        let judged = read.subtracting(model.withClangModule)
        self.judged = judged

        var declaringOperators = Set<ModuleID>()
        var exported = [[String]](repeating: [], count: model.modules.count)
        for (module, moduleFiles) in files.enumerated() {
            for file in moduleFiles {
                let facts = sources.facts[file]
                if facts.declarations.contains(where: { [.operator, .precedenceGroup].contains($0.kind) }) {
                    declaringOperators.insert(module)
                }
                exported[module] += facts.imports.indices.filter { facts.imports[$0].isExported }
                    .flatMap { loading.importedModules[file][$0] }
            }
        }
        self.declaringOperators = declaringOperators
        reexports = model.modules.indices.map { module in
            var modules = Set<ModuleID>()
            var opaque = Set<String>()
            var pending = exported[module]
            while let name = pending.popLast() {
                if let id = ids[name], judged.contains(id) {
                    if modules.insert(id).inserted {
                        pending += exported[id]
                    }
                } else {
                    opaque.insert(name)
                }
            }
            return (modules, opaque)
        }

        var nestingTypes = Set<ModuleID>()
        for (id, symbol) in model.symbols.enumerated()
        where [.struct, .class, .enum].contains(symbol.info.kind) && symbol.info.usr.hasPrefix("s:") {
            for module in uses.definers[id] where symbol.info.swiftModule != model.modules[module] {
                nestingTypes.insert(module)
            }
        }
        self.nestingTypes = nestingTypes
    }

    /// The module and the judged modules it re-exports.
    func provided(by module: ModuleID) -> Set<ModuleID> {
        reexports[module].modules.union([module])
    }

    /// The names of the module and of each module it re-exports, as far as the scan reads them.
    func provided(byName name: String) -> Set<String> {
        guard let module = ids[name] else {
            return [name]
        }
        return Set(provided(by: module).map { model.modules[$0] }).union(reexports[module].opaque)
    }

    /// The verdict on an import whatever code of its file the store cannot judge, which only holds back an unused one.
    ///
    /// - Parameter loading: The modules the store records the import to load; none if no record compiled it.
    func verdict(
        on imported: Import, loading: Set<String>, in file: FileID, _ sources: Sources, _ uses: Uses
    ) -> ImportUse.Verdict {
        guard !loading.isEmpty else {
            return .notJudged(.notCompiled)
        }
        let modules = loading.compactMap { ids[$0] }.filter(judged.contains)
        guard modules.count == loading.count else {
            return .notJudged(.notFirstParty)
        }
        if imported.isExported {
            return .reexport
        }
        if sources.modules[file].contains(where: modules.contains) {
            return .notJudged(.ownModule)
        }
        if imported.attributes.contains(where: { $0.name == "preconcurrency" }) {
            return .notJudged(.preconcurrency)
        }
        let provided = modules.reduce(into: Set<ModuleID>()) { $0.formUnion(self.provided(by: $1)) }
        if uses.used[file].keys.contains(where: { !provided.isDisjoint(with: $0.definers) })
            || uses.requiredModules[file].contains(where: { !provided.isDisjoint(with: $0) })
        {
            return .used
        }
        if !provided.isDisjoint(with: nestingTypes) {
            return .notJudged(.nestedType)
        }
        if !provided.isDisjoint(with: declaringOperators) {
            return .notJudged(.operatorDeclaration)
        }
        let imports = sources.facts[file].imports
        // An `@_implementationOnly` or `@_spiOnly` import gives the file's public declarations nothing.
        let covering = imports.indices.filter { index in
            imports[index].path.count == 1 && !imports[index].isRestricted
                && imports[index].access.covers(imported.access)
        }
        let covered = modules.allSatisfy { module in
            reexports[module].opaque.allSatisfy { name in
                covering.contains { importedModules[file][$0].contains(name) }
            }
        }
        return covered ? .unused : .notJudged(.opaqueReexport)
    }
}

/// What the compilations the store records load, by module name: each the modules its files import and, transitively,
/// those the files of each loaded module import for their clients.
///
/// Which compilation of a module another compilation loads is not recorded, so what a compilation may load is read
/// from every compilation of each module it loads, and what it surely loads from what every compilation of it does. A
/// module the scan reads no files of loads nothing it knows.
struct Loading {
    /// The files of the modules with a first-party file.
    let sources: Sources
    /// For each record, the module each import of its file that it compiled loads, by the import's index: the module
    /// the store records at the import's name, which a module alias makes another than the name written.
    let compiledImports: [[Int: String]]
    /// For each file, the modules each of its imports loads in the records that compiled it, by the import's index;
    /// none for an import no record compiled.
    let importedModules: [[Set<String>]]
    private let moduleNames: [String]
    /// For each compilation, the files it compiled and the import each of its records compiled, with the module that
    /// import loads.
    let compilations: [(module: String, files: Set<FileID>, imports: [(site: ImportUse.Site, module: String)])]
    /// For each module, the modules a compilation that loads it may load with it.
    let mayExpose: [String: Set<String>]
    /// For each compilation, the modules it may load.
    let mayLoad: [Set<String>]
    /// For each file, the compilations that compiled it.
    let compilationsOfFile: [FileID: [Int]]
    /// For each record, the compilations that compiled it.
    let compilationsOfRecord: [RecordID: [Int]]

    init(_ model: StoreModel, _ sources: Sources) {
        self.sources = sources
        moduleNames = model.modules
        var compiledImports = [[Int: String]](repeating: [:], count: model.records.count)
        var importedModules = sources.facts.map { [Set<String>](repeating: [], count: $0.imports.count) }
        for (recordID, record) in model.records.enumerated() {
            guard let file = sources.fileOfRecord[recordID], let names = record.names else {
                continue
            }
            let imports = sources.facts[file].imports
            for (symbol, position) in names.unrelated where model.symbols[symbol].info.kind == .module {
                if let index = imports.firstIndex(where: { $0.position == position }) {
                    compiledImports[recordID][index] = model.symbols[symbol].info.name
                    importedModules[file][index].insert(model.symbols[symbol].info.name)
                }
            }
        }
        self.compiledImports = compiledImports
        self.importedModules = importedModules
        compilations = model.compilations.map { compilation in
            var files = Set<FileID>()
            var imports: [(site: ImportUse.Site, module: String)] = []
            for record in compilation.records {
                guard let file = sources.fileOfRecord[record] else {
                    continue
                }
                files.insert(file)
                imports += compiledImports[record].sorted { $0.key < $1.key }.map { index, module in
                    (ImportUse.Site(file: file, index: index), module)
                }
            }
            return (model.modules[compilation.module], files, imports)
        }
        var clientImports: [String: Set<String>] = [:]
        for compilation in compilations {
            for (site, module) in compilation.imports
            where sources.facts[site.file].imports[site.index].mayLoadForClients {
                clientImports[compilation.module, default: []].insert(module)
            }
        }
        func closure(from start: Set<String>) -> Set<String> {
            var reached = start
            var pending = Array(start)
            while let name = pending.popLast() {
                for next in clientImports[name, default: []] where reached.insert(next).inserted {
                    pending.append(next)
                }
            }
            return reached
        }
        mayExpose = clientImports.mapValues(closure(from:))
        mayLoad = compilations.map { closure(from: Set($0.imports.map(\.module))) }
        var compilationsOfFile: [FileID: [Int]] = [:]
        for (index, compilation) in compilations.enumerated() {
            for file in compilation.files {
                compilationsOfFile[file, default: []].append(index)
            }
        }
        self.compilationsOfFile = compilationsOfFile
        var compilationsOfRecord: [RecordID: [Int]] = [:]
        for (index, compilation) in model.compilations.enumerated() {
            for record in compilation.records {
                compilationsOfRecord[record, default: []].append(index)
            }
        }
        self.compilationsOfRecord = compilationsOfRecord
    }

    /// The modules a compilation of `file` may load, its own module included.
    func loadable(by file: FileID) -> Set<String> {
        loadable(in: compilationsOfFile[file, default: []])
    }

    /// The modules a compilation that compiled `record` may load, its own module included.
    func loadable(compiling record: RecordID) -> Set<String> {
        loadable(in: compilationsOfRecord[record, default: []])
    }

    private func loadable(in indices: [Int]) -> Set<String> {
        indices.reduce(into: Set<String>()) { loadable, index in
            loadable.formUnion(mayLoad[index])
            loadable.insert(compilations[index].module)
        }
    }

    /// The imports of `unused` to keep so that deleting the others unloads no module from any compilation: for each
    /// module a compilation may load that it would no longer surely load, each unused import that may load it there.
    func loaders(toKeep unused: Set<ImportUse.Site>) -> Set<ImportUse.Site> {
        let kept = compilations.map { compilation in
            compilation.imports.filter { !unused.contains($0.site) }
        }
        let surelyExposed = surelyExposed(by: kept)
        var loaders = Set<ImportUse.Site>()
        for (index, compilation) in compilations.enumerated() {
            let surelyLoaded = kept[index].reduce(into: Set<String>()) { loaded, imported in
                loaded.insert(imported.module)
                loaded.formUnion(surelyExposed[imported.module, default: []])
            }
            let lost = mayLoad[index].subtracting(surelyLoaded)
            guard !lost.isEmpty else {
                continue
            }
            let loading = mayLoad[index].union([compilation.module])
            for site in unused {
                let imported = sources.facts[site.file].imports[site.index]
                let brought = importedModules[site.file][site.index].reduce(into: Set<String>()) {
                    $0.insert($1)
                    $0.formUnion(mayExpose[$1, default: []])
                }
                guard !lost.isDisjoint(with: brought) else {
                    continue
                }
                let loadsThere =
                    imported.mayLoadForClients
                    && sources.modules[site.file].contains { loading.contains(moduleNames[$0]) }
                if compilation.files.contains(site.file) || loadsThere {
                    loaders.insert(site)
                }
            }
        }
        return loaders
    }

    /// For each module, the modules every compilation that loads it surely loads with it, when each compilation keeps
    /// only the imports in `kept`.
    private func surelyExposed(by kept: [[(site: ImportUse.Site, module: String)]]) -> [String: Set<String>] {
        let clientImports = kept.map { imports in
            imports.filter { sources.facts[$0.site.file].imports[$0.site.index].loadsForClients }.map(\.module)
        }
        let compilationsOfModule = Dictionary(grouping: compilations.indices) { compilations[$0].module }
        // The least fixed point, grown from nothing, so that what it holds every compilation is shown to load.
        var exposed: [String: Set<String>] = [:]
        var changed = true
        while changed {
            changed = false
            for (module, indices) in compilationsOfModule {
                let loaded = indices.map { index in
                    clientImports[index].reduce(into: Set<String>()) { loaded, imported in
                        loaded.insert(imported)
                        loaded.formUnion(exposed[imported, default: []])
                    }
                }
                let surely = loaded.dropFirst().reduce(loaded[0]) { $0.intersection($1) }
                if surely != exposed[module, default: []] {
                    exposed[module] = surely
                    changed = true
                }
            }
        }
        return exposed
    }
}

extension Import {
    fileprivate var isExported: Bool {
        attributes.contains { $0.name == "_exported" }
    }

    /// Whether the module whose file writes it may load the imported module for its clients: any import but an
    /// `@_implementationOnly` one may.
    fileprivate var mayLoadForClients: Bool {
        !attributes.contains { $0.name == "_implementationOnly" }
    }

    /// Whether the module whose file writes it loads the imported module for its clients however it is built: a public
    /// import does, or one without an access level of a module that does not import internally by default or is built
    /// without library evolution; a module built with library evolution loads no other import for its clients.
    fileprivate var loadsForClients: Bool {
        !isRestricted && [nil, .public].contains(access)
    }

    /// Whether it is `@_implementationOnly` or `@_spiOnly`, which make the module available to fewer declarations.
    fileprivate var isRestricted: Bool {
        attributes.contains { ["_implementationOnly", "_spiOnly"].contains($0.name) }
    }

    /// The access level its modifier spells; `nil` for none.
    fileprivate var access: ImportAccess? {
        modifiers.lazy.compactMap { ImportAccess(rawValue: $0.name) }.first
    }
}

/// An import's spelled access level, in increasing order.
private enum ImportAccess: String, Comparable, CaseIterable {
    case `private`
    case `fileprivate`
    case `internal`
    case `package`
    case `public`

    static func < (lhs: ImportAccess, rhs: ImportAccess) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }
}

extension Optional where Wrapped == ImportAccess {
    /// Whether an import at this level gives a module at least the access an import at `other` does. A plain
    /// import's level depends on the language mode, so it covers only another plain import or one no higher than
    /// `internal`, and only `public` covers it.
    fileprivate func covers(_ other: ImportAccess?) -> Bool {
        switch (self, other) {
        case (nil, nil): true
        case (nil, let other?): other <= .internal
        case (let level?, nil): level == .public
        case (let level?, let other?): level >= other
        }
    }
}
