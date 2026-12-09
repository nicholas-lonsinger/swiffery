import Foundation
import IndexStoreReader
import SourceFacts

typealias SymbolID = Int
typealias RecordID = Int
typealias ModuleID = Int
typealias FileID = Int

/// What one index store records about the first-party code under a root.
///
/// A symbol is any declaration a non-system record defines or names. Only the Swift declarations first-party records
/// define are *defined* here; every other symbol — a system or package declaration, one written in another language,
/// or one a record outside the first-party files defines — is outside the analyzed code. The uses every non-system
/// record makes count, whoever defines what they use, and so do the references the store leaves out that the source
/// shows, once `Codebase` adds them.
struct StoreModel {
    struct Symbol {
        let info: IndexSymbol
        fileprivate(set) var definitions: [Definition] = []
        /// What the declaration is a child of: a member's type or extension, an accessor's property or subscript, a
        /// parameter's function.
        fileprivate(set) var parent: SymbolID?
        fileprivate(set) var isAccessor = false
        /// The type an extension extends.
        fileprivate(set) var extendedType: SymbolID?
        /// The superclass and protocols a type or an extension declares, and an enumeration's raw type.
        fileprivate(set) var supertypes: [SymbolID] = []
        /// The declarations it overrides or witnesses, as `witnesses` records them.
        fileprivate(set) var bases: [SymbolID] = []
        /// Whether a reference to it is one the compiler wrote, as a call a result builder's transformation makes.
        fileprivate(set) var isReferencedImplicitly = false
        /// The modules whose records define or declare it, in any language.
        fileprivate(set) var definingModules: [ModuleID] = []

        init(info: IndexSymbol) {
            self.info = info
        }

        var isDefined: Bool {
            !definitions.isEmpty
        }

        /// Whether the compiler wrote every definition: a synthesized member, or a macro's expansion.
        var isImplicit: Bool {
            definitions.allSatisfy(\.isImplicit)
        }
    }

    struct Location: Hashable {
        let record: RecordID
        let line: Int
        let column: Int
    }

    /// A definition in a first-party file.
    struct Definition {
        let location: Location
        let file: FileID
        let isImplicit: Bool
    }

    /// A non-system record: the file it indexes — relative to the root for a first-party file, as the store records
    /// it otherwise — and the modules whose units name it.
    struct Record {
        let path: String
        let modules: [ModuleID]
        /// The first-party file it indexes, by index in `files`; `nil` for any other file.
        let file: FileID?
        /// What its occurrences name, for a record of a module that compiles a first-party file; `nil` for any other.
        fileprivate(set) var names: Names?
    }

    /// What a record's occurrences name.
    struct Names {
        /// Each symbol an occurrence defines or names with a relation, and each symbol a relation names.
        fileprivate(set) var related: Set<SymbolID> = []
        /// Each reference that names its symbol with no relation, as the references in an import do, and where.
        fileprivate(set) var unrelated: [(symbol: SymbolID, position: Position)] = []
    }

    /// One compilation of a module: the records of the files it compiled.
    ///
    /// A store can hold several compilations of a module, as two configurations of one target, each compiling its
    /// own files with its own flags. Each unit is one file's part in a compilation, and a compilation's units are those
    /// of one module and target that write their output to one directory: a build system gives each compilation's
    /// objects a directory of their own.
    struct Compilation {
        let module: ModuleID
        let records: [RecordID]
        /// For each of `records`, the modules the unit that compiled its file records loading for it from outside the
        /// system's directories, by `StoreModel.module(loadedBy:)`: those its file imports, but a declaring module a
        /// cross-import overlay shadows, each cross-import overlay its imports load, and its module's own Clang half.
        let loadedModules: [Set<String>]
    }

    /// A first-party file: its path relative to the root, and the path the store records, from which it is read.
    struct File {
        let path: String
        let storedPath: String
    }

    /// An occurrence of `target` that a relation attributes to `user`: a reference written in a declaration, a
    /// supertype or protocol a type or extension declares (`baseOf`), or the type an extension extends (`extendedBy`).
    struct Use {
        let user: SymbolID
        let target: SymbolID
        let location: Location
    }

    struct Reference {
        let target: SymbolID
        let location: Location
    }

    /// A declaration that overrides another, or witnesses a requirement.
    struct Witness: Hashable {
        let witness: SymbolID
        let base: SymbolID
        /// The type, or the extension of it, whose conformance is declared apart from the witness's definition and
        /// records the witnessing: a conformance a superclass's member or a protocol extension's satisfies, or one an
        /// extension declares for members written elsewhere. `nil` where the witness's own definition records it.
        let conformer: SymbolID?
        /// Where the store records the witnessing: the witness's definition, or the conformance's declaration.
        let location: Location
    }

    private(set) var symbols: [Symbol] = []
    private(set) var records: [Record] = []
    /// The first-party files the records index, sorted by path.
    let files: [File]
    /// The modules of the non-system units, sorted by name.
    let modules: [String]
    /// The modules each module depends on.
    let dependencies: [[ModuleID]]
    /// The modules whose Swift files are compiled with a Clang module of the same name, as a mixed-language target's
    /// are, or with a bridging header, which the store records as a dependency on a unit of the module `__ObjC`: the
    /// store records the declarations of either under no module the scan knows.
    let withClangModule: Set<ModuleID>
    /// Sorted by module, target and output directory.
    let compilations: [Compilation]
    private(set) var uses: [Use] = []
    /// Each declaration's overriding or witnessing of another, once for each occurrence that records it.
    private(set) var witnesses: [Witness] = []
    /// The references no relation attributes to a declaration.
    private(set) var unattributedReferences: [Reference] = []
    /// The references the compiler did not write to a function or initializer that do not call it: one passed as a
    /// value, or named by `#selector`.
    private(set) var nonCallReferences: [Reference] = []
    private var symbolIDs: [String: SymbolID] = [:]

    /// The model of the first-party code `tree` holds, from the non-system units of `contents` whose main file still
    /// exists and the records they name.
    ///
    /// - Throws: `ScanError` when no such unit compiles a first-party file, as the root is not where the store's
    ///   sources are, or when whether a file is first-party cannot be read.
    init(store contents: IndexStoreContents, tree: SourceTree) throws {
        var paths = FirstPartyPaths(tree: tree)
        var recordFiles: [RecordFile: (path: String, isFirstParty: Bool, modules: Set<String>)] = [:]
        var moduleDependencies: [String: Set<String>] = [:]
        var withClangModule: Set<String> = []
        var compilationRecords: [CompilationKey: [RecordFile: Set<String>]] = [:]
        var compilesFirstPartyFile = false
        // An incremental build keeps the unit and record of a file it no longer compiles.
        for unit in contents.units where !unit.isSystem {
            guard let mainFile = unit.mainFile, FileManager.default.fileExists(atPath: mainFile) else {
                continue
            }
            if try paths.firstPartyPath(of: mainFile) != nil {
                compilesFirstPartyFile = true
            }
            var dependencies = moduleDependencies[unit.moduleName, default: []]
            let compilation = CompilationKey(
                module: unit.moduleName, target: unit.target,
                outputDirectory: URL(fileURLWithPath: unit.outputFile).deletingLastPathComponent().path)
            var loaded = Set<String>()
            for dependency in unit.dependencies where dependency.kind == .unit {
                let module = Self.module(loadedBy: dependency)
                dependencies.insert(module)
                if !dependency.isSystem {
                    loaded.insert(module)
                }
                if [unit.moduleName, "__ObjC"].contains(dependency.moduleName) {
                    withClangModule.insert(unit.moduleName)
                }
            }
            for dependency in unit.dependencies where dependency.kind == .record && !dependency.isSystem {
                let recordFile = RecordFile(name: dependency.name, storedPath: dependency.filePath)
                compilationRecords[compilation, default: [:]][recordFile, default: []].formUnion(loaded)
                let firstPartyPath = try paths.firstPartyPath(of: dependency.filePath)
                recordFiles[recordFile, default: (firstPartyPath ?? dependency.filePath, firstPartyPath != nil, [])]
                    .modules.insert(unit.moduleName)
            }
            moduleDependencies[unit.moduleName] = dependencies
        }
        guard compilesFirstPartyFile else {
            throw ScanError(Self.noFirstPartyFile(in: contents, root: tree.root))
        }

        let modules = moduleDependencies.keys.sorted()
        let moduleIDs = Dictionary(uniqueKeysWithValues: modules.enumerated().map { ($1, $0) })
        self.modules = modules
        dependencies = modules.indices.map { module in
            moduleDependencies[modules[module]]!.compactMap { moduleIDs[$0] }.filter { $0 != module }.sorted()
        }
        self.withClangModule = Set(withClangModule.map { moduleIDs[$0]! })
        // A file compiled into two modules has a record for each.
        var storedPaths: [String: String] = [:]
        var withFirstPartyFile = Set<String>()
        for (recordFile, file) in recordFiles where file.isFirstParty {
            storedPaths[file.path] = recordFile.storedPath
            withFirstPartyFile.formUnion(file.modules)
        }
        files = storedPaths.keys.sorted().map { File(path: $0, storedPath: storedPaths[$0]!) }
        let fileIDs = Dictionary(uniqueKeysWithValues: files.enumerated().map { ($1.path, $0) })
        // The store names a record by its file's name and its contents, so files of one name that index the same
        // occurrences, as two holding only the same imports do, share a record.
        let filesOfRecord = Dictionary(grouping: recordFiles.keys.sorted(), by: \.name)
        let recordFileOrder = contents.records.flatMap { filesOfRecord[$0.name] ?? [] }
        let recordIDs = Dictionary(uniqueKeysWithValues: recordFileOrder.enumerated().map { ($1, $0) })
        compilations = compilationRecords.keys.sorted().map { key in
            let records = compilationRecords[key]!.map { (recordIDs[$0]!, $1) }.sorted { $0.0 < $1.0 }
            return Compilation(
                module: moduleIDs[key.module]!, records: records.map(\.0), loadedModules: records.map(\.1))
        }
        for record in contents.records {
            for recordFile in filesOfRecord[record.name] ?? [] {
                let file = recordFiles[recordFile]!
                let fileID = file.isFirstParty ? fileIDs[file.path] : nil
                records.append(
                    Record(path: file.path, modules: file.modules.map { moduleIDs[$0]! }.sorted(), file: fileID))
                add(
                    record, as: records.count - 1, file: fileID,
                    keepingNames: !withFirstPartyFile.isDisjoint(with: file.modules))
            }
        }
    }

    /// The module a unit loaded from the file `dependency` names: the one the file is named for, as the compiler names
    /// a Swift module's file, `M.swiftmodule` or `M.swiftinterface`, alone, in a directory of that name, or with a `-`
    /// and a hash after the name; else the module the store records.
    ///
    /// The store records a cross-import overlay whose name starts with `_` under the name of the module that declares
    /// it, which it re-exports, so that only its file tells it from that module.
    static func module(loadedBy dependency: UnitDependency) -> String {
        let components = dependency.filePath.split(whereSeparator: { $0 == "/" || $0 == "\\" })
        for index in components.indices.reversed() {
            let component = components[index]
            guard let suffix = [".swiftmodule", ".swiftinterface"].first(where: component.hasSuffix) else {
                continue
            }
            if index > components.startIndex, components[index - 1].hasSuffix(".swiftmodule") {
                continue
            }
            let name = component.dropLast(suffix.count).prefix { $0 != "-" }
            return name.isEmpty ? dependency.moduleName : String(name)
        }
        return dependency.moduleName
    }

    /// Why a store compiles no first-party file of `root`, naming a file it records.
    private static func noFirstPartyFile(in contents: IndexStoreContents, root: String) -> String {
        guard let compiled = contents.units.filter({ !$0.isSystem }).compactMap(\.mainFile).min() else {
            return "the index store records no source file"
        }
        return "no file the index store compiles exists under the root \(root); the store records \(compiled), for one"
    }

    /// Adds what `record` records; only a record of a first-party file defines symbols.
    private mutating func add(_ record: IndexRecord, as recordID: RecordID, file: FileID?, keepingNames: Bool) {
        var ids: [SymbolID] = []
        for symbol in record.symbols {
            ids.append(intern(symbol))
        }
        var names = Names()
        for occurrence in record.occurrences {
            let symbol = ids[occurrence.symbol]
            let location = Location(record: recordID, line: occurrence.line, column: occurrence.column)
            if keepingNames {
                names.add(occurrence, symbol, ids)
            }
            if !occurrence.roles.isDisjoint(with: [.definition, .declaration]) {
                for module in records[recordID].modules where !symbols[symbol].definingModules.contains(module) {
                    symbols[symbol].definingModules.append(module)
                }
                guard let file, record.symbols[occurrence.symbol].language == .swift else {
                    continue
                }
                symbols[symbol].definitions.append(
                    Definition(location: location, file: file, isImplicit: occurrence.roles.contains(.implicit)))
                for relation in occurrence.relations {
                    let related = ids[relation.symbol]
                    if relation.roles.contains(.childOf), symbols[symbol].parent == nil {
                        symbols[symbol].parent = related
                    }
                    if relation.roles.contains(.accessorOf) {
                        symbols[symbol].isAccessor = true
                    }
                    if relation.roles.contains(.overrideOf) {
                        addWitness(Witness(witness: symbol, base: related, conformer: nil, location: location))
                    }
                }
            } else if occurrence.roles.contains(.reference) {
                if occurrence.roles.contains(.implicit) {
                    symbols[symbol].isReferencedImplicitly = true
                } else if !occurrence.roles.contains(.call), Self.functionKinds.contains(symbols[symbol].info.kind) {
                    nonCallReferences.append(Reference(target: symbol, location: location))
                }
                var isAttributed = false
                for relation in occurrence.relations
                where !relation.roles.isDisjoint(with: [.containedBy, .calledBy, .baseOf, .extendedBy]) {
                    let user = ids[relation.symbol]
                    uses.append(Use(user: user, target: symbol, location: location))
                    if relation.roles.contains(.extendedBy) {
                        symbols[user].extendedType = symbol
                    }
                    if relation.roles.contains(.baseOf) {
                        symbols[user].supertypes.append(symbol)
                    }
                    isAttributed = true
                }
                if !isAttributed {
                    unattributedReferences.append(Reference(target: symbol, location: location))
                }
            } else {
                // A conformance declared apart from its witness records the witness's `overrideOf` here, on an
                // occurrence that neither defines nor references the witness, contained by the conforming type or the
                // extension that declares the conformance.
                let conformer = occurrence.relations.first { $0.roles.contains(.containedBy) }.map { ids[$0.symbol] }
                for relation in occurrence.relations where relation.roles.contains(.overrideOf) {
                    addWitness(
                        Witness(witness: symbol, base: ids[relation.symbol], conformer: conformer, location: location))
                }
            }
        }
        if keepingNames {
            records[recordID].names = names
        }
    }

    /// Adds a reference to `target` that the store does not record, at `location`, written in `user`, or outside every
    /// declaration when it is `nil`.
    mutating func addReference(to target: SymbolID, at location: Location, by user: SymbolID?) {
        if let user {
            uses.append(Use(user: user, target: target, location: location))
            records[location.record].names?.related.insert(target)
        } else {
            unattributedReferences.append(Reference(target: target, location: location))
            records[location.record].names?.unrelated.append((target, location.position))
        }
    }

    private static let functionKinds: Set<SymbolKind> = [
        .function, .instanceMethod, .classMethod, .staticMethod, .constructor,
    ]

    /// The symbol whose USR is `usr`, if a record names it.
    func symbol(withUSR usr: String) -> SymbolID? {
        symbolIDs[usr]
    }

    private mutating func intern(_ info: IndexSymbol) -> SymbolID {
        if let id = symbolIDs[info.usr] {
            return id
        }
        symbols.append(Symbol(info: info))
        symbolIDs[info.usr] = symbols.count - 1
        return symbols.count - 1
    }

    private mutating func addWitness(_ witness: Witness) {
        witnesses.append(witness)
        if !symbols[witness.witness].bases.contains(witness.base) {
            symbols[witness.witness].bases.append(witness.base)
        }
    }

    /// Whether a declaration is a member of a type: one written in a type or an extension, or one no first-party file
    /// defines, as a member the compiler synthesizes is, but a module.
    func isMember(_ symbol: SymbolID) -> Bool {
        guard symbols[symbol].isDefined else {
            return symbols[symbol].info.kind != .module
        }
        var current = symbols[symbol].parent
        while let candidate = current {
            if [.class, .struct, .enum, .protocol, .extension].contains(symbols[candidate].info.kind) {
                return true
            }
            current = symbols[candidate].parent
        }
        return false
    }

    /// The type a declaration belongs to: the nearest enclosing struct, class, enum or protocol, or the type an
    /// enclosing extension extends.
    func enclosingType(of symbol: SymbolID) -> SymbolID? {
        var current = symbols[symbol].parent
        while let candidate = current {
            switch symbols[candidate].info.kind {
            case .class, .struct, .enum, .protocol:
                return candidate
            case .extension:
                return symbols[candidate].extendedType
            default:
                current = symbols[candidate].parent
            }
        }
        return nil
    }

    /// The conforming type, or the subclass, a witnessing or an overriding is for: the type of the conformer, else the
    /// witness's own; `nil` for a protocol, as a protocol extension's member witnesses only through a conformance,
    /// which records it apart.
    func conformingType(of witness: Witness) -> SymbolID? {
        let written = witness.conformer.map { symbols[$0].extendedType ?? $0 }
        guard let type = written ?? enclosingType(of: witness.witness), symbols[type].info.kind != .protocol else {
            return nil
        }
        return type
    }

    /// The associated types each first-party protocol declares.
    func associatedTypes() -> [SymbolID: [SymbolID]] {
        var associatedTypes: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in symbols.enumerated()
        where symbol.isDefined && symbol.info.subkind == .swiftAssociatedType {
            if let owner = symbol.parent {
                associatedTypes[owner, default: []].append(id)
            }
        }
        return associatedTypes
    }
}

extension StoreModel.Names {
    fileprivate mutating func add(_ occurrence: SymbolOccurrence, _ symbol: SymbolID, _ ids: [SymbolID]) {
        if occurrence.relations.isEmpty, occurrence.roles.isDisjoint(with: [.definition, .declaration]) {
            unrelated.append((symbol, Position(line: occurrence.line, column: occurrence.column)))
        } else {
            related.insert(symbol)
            for relation in occurrence.relations {
                related.insert(ids[relation.symbol])
            }
        }
    }
}

/// A record as one file's: the store names a record by its file's name and contents, not its path.
private struct RecordFile: Hashable, Comparable {
    let name: String
    let storedPath: String

    static func < (lhs: RecordFile, rhs: RecordFile) -> Bool {
        (lhs.name, lhs.storedPath) < (rhs.name, rhs.storedPath)
    }
}

/// What tells one compilation's units from another's.
private struct CompilationKey: Hashable, Comparable {
    let module: String
    let target: String
    let outputDirectory: String

    static func < (lhs: CompilationKey, rhs: CompilationKey) -> Bool {
        (lhs.module, lhs.target, lhs.outputDirectory) < (rhs.module, rhs.target, rhs.outputDirectory)
    }
}

/// `SourceTree.firstPartyPath(of:)`, asked once per path: a unit and its record name the same file.
private struct FirstPartyPaths {
    let tree: SourceTree
    private var answers: [String: String?] = [:]

    init(tree: SourceTree) {
        self.tree = tree
    }

    mutating func firstPartyPath(of path: String) throws -> String? {
        if let answer = answers[path] {
            return answer
        }
        let answer = try tree.firstPartyPath(of: path)
        answers[path] = answer
        return answer
    }
}
