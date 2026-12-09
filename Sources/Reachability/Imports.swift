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
        /// The file holds code no compilation compiled, in these clauses, which could use the module; but for that
        /// code, the import is unused.
        case undecided(by: Set<ClauseID>)
        /// The file's code may need it for what the store does not show, as the reason says, which is one the report
        /// lists, and nothing else holds it back: nothing the store records needs it, no module it provides declares
        /// an operator, a precedence group or a type in an extension of another module's type, or re-exports a module
        /// the scan cannot read that the file does not import, and deleting it together with every import the scan
        /// reports or lists, those of verdicts `unused`, `undecided` and this, unloads no module from any compilation.
        case unshown(FileReason)
        case notJudged(Reason)
    }

    /// What in a file's code may need any of its imports where the store does not show it, in a clause a compilation
    /// compiled or not.
    enum FileReason: Hashable {
        /// The file declares an `@main` type, whose `main()` can come from a protocol extension the store records
        /// no use of: deleting an import can leave the file compiling with another module's `main()`.
        case entryPoint
        /// The file names a member where the store records no occurrence, as it records none of the members the
        /// compiler synthesizes, on a value whose type the source does not write, on a type the store records nothing
        /// of, or of a class the store does not show every superclass of: the store does not show which module the
        /// member comes from.
        case unrecordedMember
        /// The file declares something whose type's modules the compiler requires it to import, and the store records
        /// no type of it, as `RequiredImports` lists.
        case unrecordedType
        /// The file names a declaration of a module none of its imports provides, as one of a cross-import overlay its
        /// imports load, which `MemberImportVisibility` makes visible only through them: the store does not show which
        /// imports load that module, nor whether that setting is on, so the scan cannot tell whether deleting the
        /// file's imports would hide it.
        case unseenLoad

        /// Whether the report lists an import this holds back: where all that is open is what the file's own code
        /// needs, which deleting the import and building answers; not where a build that succeeds without the import
        /// may behave differently, or where the store does not show whether deleting the imports would unload a module.
        var isListed: Bool {
            switch self {
            case .unrecordedMember, .unrecordedType: true
            case .entryPoint, .unseenLoad: false
            }
        }
    }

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
        /// The file's code may need it for what the store does not show, for a reason the report does not list.
        case unlisted(FileReason)
        /// Deleting it, with the other imports the scan reports or, for one it would list, lists, may unload a module
        /// from a compilation that loads it, as `Loading` takes loads: code can use a loaded module's extension members
        /// and conformances without importing it, and the store does not record that it does.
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
            let reason = Self.fileReason(file, codebase, sources, uses, modules, loading)
            let facts = codebase.files[file]
            let uncompiledCode = Set(
                facts.clauses.indices.filter { clause in
                    !facts.clauses[clause].holdsOnlyImports && !codebase.compiledClauses[file][clause]
                }.map { ClauseID(file: file, index: $0) })
            for (index, imported) in sources.facts[file].imports.enumerated() {
                let verdict = modules.verdict(
                    on: imported, loading: loading.importedModules[file][index], in: file, fileReason: reason, sources,
                    uses)
                verdicts[Site(file: file, index: index)] =
                    verdict == .unused && !uncompiledCode.isEmpty ? .undecided(by: uncompiledCode) : verdict
            }
        }
        // The imports a scan reports go all at once; those it would report but for uncompiled code go with them, and
        // those it lists as undecided with both. Marking a tier against a later one at once would hold back an import
        // for one the scan does not report, or does not list.
        let tiers: [(Verdict) -> Bool] = [
            { $0 == .unused },
            { if case .undecided = $0 { true } else { false } },
            { if case .unshown = $0 { true } else { false } },
        ]
        var deleted = Set<Site>()
        for isInTier in tiers {
            let tier = Set(verdicts.filter { isInTier($0.value) }.keys)
            deleted.formUnion(tier)
            for site in loading.loaders(toKeep: deleted) where tier.contains(site) {
                verdicts[site] = .notJudged(.keepsModuleLoaded)
                deleted.remove(site)
            }
        }
        self.verdicts = verdicts
    }

    /// Why no first-party import of a file is reported, whatever it imports: what the file's compiled code writes that
    /// the store records no use of could need any. Of several, one the report does not list.
    private static func fileReason(
        _ file: FileID, _ codebase: Codebase, _ sources: Sources, _ uses: Uses, _ modules: Modules,
        _ loading: Loading
    ) -> FileReason? {
        let reasons = [
            codebase.files[file].declarations.contains(where: { $0.attributes.contains { $0.name == "main" } })
                ? FileReason.entryPoint : nil,
            uses.hasUnrecordedMember[file] ? .unrecordedMember : nil,
            uses.hasUnrecordedType[file] ? .unrecordedType : nil,
            hasUnseenLoad(file, sources, uses, modules, loading) ? .unseenLoad : nil,
        ].compactMap(\.self)
        return reasons.first { !$0.isListed } ?? reasons.first
    }

    /// Whether the file names a declaration of a module none of its imports provides that may be visible to it only
    /// through a module it loads that none of them names, or that its compilations load where the store does not show.
    private static func hasUnseenLoad(
        _ file: FileID, _ sources: Sources, _ uses: Uses, _ modules: Modules, _ loading: Loading
    ) -> Bool {
        // A declaration is visible where the file's imports provide it, or a module they load without naming it does,
        // and, without `MemberImportVisibility`, which the store does not show, a member is visible wherever its module
        // is loaded.
        let loadable = loading.loadable(by: file)
        let provided = Set(sources.modules[file].map { modules.model.modules[$0] })
            .union(loading.importedModules[file].joined().flatMap(modules.provided(byName:)))
        let providedUnnamed = Set(loading.loadedUnnamed[file].flatMap(modules.provided(byName:)))
        return uses.used[file].contains { use in
            let definers = use.definers.map { modules.model.modules[$0] }
            return modules.read.isSuperset(of: use.definers) && !definers.contains(where: provided.contains)
                && (!use.isMember || definers.contains(where: providedUnnamed.contains)
                    || !definers.contains(where: loadable.contains))
        }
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

    /// For each symbol, the modules whose records define it.
    ///
    /// A symbol the compiler synthesizes is defined nowhere, and is taken to be defined by the module its USR names
    /// first, the module of the type it belongs to; a module is defined by itself.
    let definers: [[ModuleID]]
    /// For each file, what its records' occurrences name, and relate them to, outside its imports, the members it
    /// names where they record nothing, and what the compiler looks up for its code by a name it does not write; none
    /// that no module the store records defines.
    let used: [Set<Use>]
    /// For each first-party file, the types and conformances `RequiredImports` lists, by the modules one of which may
    /// declare each.
    let requiredModules: [Set<Set<ModuleID>>]
    /// For each first-party file, whether it names a member where none of its records holds an occurrence whose
    /// declaring modules `WrittenTypes` does not show.
    let hasUnrecordedMember: [Bool]
    /// For each first-party file, whether it declares something whose type `RequiredImports` needs and does not read.
    let hasUnrecordedType: [Bool]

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

        var used = [Set<Use>](repeating: [], count: sources.facts.count)
        for (recordID, record) in model.records.enumerated() {
            guard let file = sources.fileOfRecord[recordID], let names = record.names else {
                continue
            }
            let imports = sources.facts[file].imports
            used[file].formUnion(names.related.lazy.compactMap { symbolUses[$0] })
            for (symbol, position) in names.unrelated where !imports.contains(where: { $0.range.contains(position) }) {
                if let use = symbolUses[symbol] {
                    used[file].insert(use)
                }
            }
        }
        for reference in codebase.compilerLookups {
            if let file = sources.fileOfRecord[reference.location.record], let use = symbolUses[reference.target] {
                used[file].insert(use)
            }
        }

        let types = codebase.writtenTypes
        var hasUnrecordedMember = [Bool](repeating: false, count: codebase.files.count)
        for file in codebase.files.indices {
            for member in codebase.files[file].memberNames where !types.isRecorded(member.position, in: file) {
                guard let declarers = types.declarers(of: member, in: file) else {
                    hasUnrecordedMember[file] = true
                    continue
                }
                let modules = Set(declarers.flatMap { definers[$0] })
                if !modules.isEmpty {
                    used[file].insert(Use(definers: modules, isMember: true))
                }
            }
        }
        let requiredImports = RequiredImports(codebase)
        self.used = used
        requiredModules = requiredImports.declaringModules
        self.hasUnrecordedMember = hasUnrecordedMember
        hasUnrecordedType = requiredImports.hasUnrecordedType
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

    /// What the store and the sources show of an import: what the file uses and what the module provides decide it
    /// before the file's code whose needs the store does not show, which holds back only an import nothing else does.
    ///
    /// - Parameter loading: The modules the store records the import to load; none if no record compiled it.
    func verdict(
        on imported: Import, loading: Set<String>, in file: FileID, fileReason: ImportUse.FileReason?,
        _ sources: Sources, _ uses: Uses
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
        if uses.used[file].contains(where: { !provided.isDisjoint(with: $0.definers) })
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
        guard covered else {
            return .notJudged(.opaqueReexport)
        }
        guard let fileReason else {
            return .unused
        }
        return fileReason.isListed ? .unshown(fileReason) : .notJudged(.unlisted(fileReason))
    }
}

/// What the compilations the store records load, by module name: each the modules its files load and, transitively,
/// those the files of each loaded module load for their clients.
///
/// A file loads each module one of its imports names, and each its unit records it loading from outside the system's
/// directories that none of them names: a cross-import overlay, which a file loads where its imports but `@testable`
/// ones, with the modules they re-export, include both the module that declares the overlay and the one it names with.
/// The store does not record which imports load an overlay, so such a load is taken to need every import of the file.
/// A module loaded from a system directory needs none of them: the system's own imports load it, as they load the
/// standard library, or an overlay the SDK declares between two of its own modules.
///
/// Which compilation of a module another compilation loads is not recorded, so what a compilation may load is read
/// from every compilation of each module it loads, and what it surely loads from what every compilation of it does. A
/// module the scan reads no files of loads nothing it knows.
struct Loading {
    /// A module a compilation loads for one of its files, and the imports of the file it needs.
    struct Load {
        let module: String
        let sites: [ImportUse.Site]
        /// Whether the compilation may load the module for its clients.
        let mayLoadForClients: Bool
        /// Whether it loads the module for its clients however its module is built.
        let loadsForClients: Bool
    }

    /// The files of the modules with a first-party file.
    let sources: Sources
    /// For each record, the module each import of its file that it compiled loads, by the import's index: the module
    /// the store records at the import's name, which a module alias makes another than the name written.
    let compiledImports: [[Int: String]]
    /// For each file, the modules each of its imports loads in the records that compiled it, by the import's index;
    /// none for an import no record compiled.
    let importedModules: [[Set<String>]]
    /// For each file, the modules a compilation of it loads for it that none of its imports names.
    let loadedUnnamed: [Set<String>]
    /// For each compilation, its module, the files it compiled and the modules it loads for them.
    let compilations: [(module: String, files: Set<FileID>, loads: [Load])]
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
        var loadedUnnamed = [Set<String>](repeating: [], count: sources.facts.count)
        compilations = model.compilations.map { compilation in
            let module = model.modules[compilation.module]
            var files = Set<FileID>()
            var loads: [Load] = []
            for (record, loaded) in zip(compilation.records, compilation.loadedModules) {
                guard let file = sources.fileOfRecord[record] else {
                    continue
                }
                files.insert(file)
                let imports = compiledImports[record].sorted { $0.key < $1.key }.map { index, module in
                    (site: ImportUse.Site(file: file, index: index), module: module)
                }
                func load(_ module: String, needing imports: [(site: ImportUse.Site, module: String)]) -> Load {
                    let written = imports.map { sources.facts[$0.site.file].imports[$0.site.index] }
                    return Load(
                        module: module, sites: imports.map(\.site),
                        mayLoadForClients: written.contains(where: \.mayLoadForClients),
                        loadsForClients: !written.isEmpty && written.allSatisfy(\.loadsForClients))
                }
                loads += imports.map { load($0.module, needing: [$0]) }
                // A submodule's import loads its top-level module; the module's own Clang half, or its bridging
                // header, is loaded for every file.
                let named = Set(imports.map { $0.module.prefix { $0 != "." } }.map(String.init))
                for unnamed in loaded.subtracting(named).subtracting([module, "__ObjC"]).sorted() {
                    loadedUnnamed[file].insert(unnamed)
                    loads.append(load(unnamed, needing: imports))
                }
            }
            return (module, files, loads)
        }
        self.loadedUnnamed = loadedUnnamed
        var clientImports: [String: Set<String>] = [:]
        for compilation in compilations {
            for load in compilation.loads where load.mayLoadForClients {
                clientImports[compilation.module, default: []].insert(load.module)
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
        mayLoad = compilations.map { closure(from: Set($0.loads.map(\.module))) }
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
    /// module a compilation may load that it would no longer surely load, each unused import a load that may bring it
    /// there needs.
    func loaders(toKeep unused: Set<ImportUse.Site>) -> Set<ImportUse.Site> {
        let kept = compilations.map { compilation in
            compilation.loads.filter { $0.sites.allSatisfy { !unused.contains($0) } }
        }
        let surelyExposed = surelyExposed(by: kept)
        let compilationsOfModule = Dictionary(grouping: compilations.indices) { compilations[$0].module }
        var loaders = Set<ImportUse.Site>()
        for (index, compilation) in compilations.enumerated() {
            let surelyLoaded = kept[index].reduce(into: Set<String>()) { loaded, load in
                loaded.insert(load.module)
                loaded.formUnion(surelyExposed[load.module, default: []])
            }
            let lost = mayLoad[index].subtracting(surelyLoaded)
            guard !lost.isEmpty else {
                continue
            }
            // The loads of this compilation, and those of each module it may load that may load for their clients.
            let loading = mayLoad[index].union([compilation.module])
            let loads =
                compilation.loads
                + loading.flatMap { module in
                    compilationsOfModule[module, default: []].filter { $0 != index }.flatMap { other in
                        compilations[other].loads.filter(\.mayLoadForClients)
                    }
                }
            for load in loads {
                let deleted = load.sites.filter(unused.contains)
                guard !deleted.isEmpty, !lost.isDisjoint(with: mayExpose[load.module, default: []].union([load.module]))
                else {
                    continue
                }
                loaders.formUnion(deleted)
            }
        }
        return loaders
    }

    /// For each module, the modules every compilation that loads it surely loads with it, when each compilation keeps
    /// only the loads in `kept`.
    private func surelyExposed(by kept: [[Load]]) -> [String: Set<String>] {
        let clientImports = kept.map { loads in
            loads.filter(\.loadsForClients).map(\.module)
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
