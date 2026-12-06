import Foundation
import IndexStoreReader

typealias SymbolID = Int
typealias RecordID = Int
typealias ModuleID = Int
typealias FileID = Int

/// What one index store records about the first-party code under a root.
///
/// A symbol is any declaration a non-system record defines or names. Only the Swift declarations first-party records
/// define are *defined* here; every other symbol — a system or package declaration, one written in another language,
/// or one a record outside the first-party files defines — is outside the analyzed code. The uses every non-system
/// record makes count, whoever defines what they use.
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
        /// The declarations it overrides or witnesses, whether recorded at its definition or at a conformance
        /// declared apart from it.
        fileprivate(set) var bases: [SymbolID] = []
        /// Whether a reference to it is one the compiler wrote, as a call a result builder's transformation makes.
        fileprivate(set) var isReferencedImplicitly = false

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

    struct Location {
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

    private(set) var symbols: [Symbol] = []
    private(set) var records: [Record] = []
    /// The first-party files the records index, sorted by path.
    let files: [File]
    /// The modules of the non-system units, sorted by name.
    let modules: [String]
    /// The modules each module depends on.
    let dependencies: [[ModuleID]]
    private(set) var uses: [Use] = []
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
        var recordFiles: [String: (path: String, storedPath: String, isFirstParty: Bool, modules: Set<String>)] = [:]
        var moduleDependencies: [String: Set<String>] = [:]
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
            for dependency in unit.dependencies {
                if dependency.kind == .unit {
                    dependencies.insert(dependency.moduleName)
                } else if dependency.kind == .record, !dependency.isSystem {
                    let firstPartyPath = try paths.firstPartyPath(of: dependency.filePath)
                    recordFiles[
                        dependency.name,
                        default: (firstPartyPath ?? dependency.filePath, dependency.filePath, firstPartyPath != nil, [])
                    ].modules.insert(unit.moduleName)
                }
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
        // A file compiled into two modules has a record for each.
        var storedPaths: [String: String] = [:]
        for file in recordFiles.values where file.isFirstParty {
            storedPaths[file.path] = file.storedPath
        }
        files = storedPaths.keys.sorted().map { File(path: $0, storedPath: storedPaths[$0]!) }
        let fileIDs = Dictionary(uniqueKeysWithValues: files.enumerated().map { ($1.path, $0) })
        for record in contents.records {
            guard let file = recordFiles[record.name] else {
                continue
            }
            let fileID = file.isFirstParty ? fileIDs[file.path] : nil
            records.append(Record(path: file.path, modules: file.modules.map { moduleIDs[$0]! }.sorted(), file: fileID))
            add(record, as: records.count - 1, file: fileID)
        }
    }

    /// Why a store compiles no first-party file of `root`, naming a file it records.
    private static func noFirstPartyFile(in contents: IndexStoreContents, root: String) -> String {
        guard let compiled = contents.units.filter({ !$0.isSystem }).compactMap(\.mainFile).min() else {
            return "the index store records no source file"
        }
        return "no file the index store compiles exists under the root \(root); the store records \(compiled), for one"
    }

    /// Adds what `record` records; only a record of a first-party file defines symbols.
    private mutating func add(_ record: IndexRecord, as recordID: RecordID, file: FileID?) {
        var ids: [SymbolID] = []
        for symbol in record.symbols {
            ids.append(intern(symbol))
        }
        for occurrence in record.occurrences {
            let symbol = ids[occurrence.symbol]
            let location = Location(record: recordID, line: occurrence.line, column: occurrence.column)
            if !occurrence.roles.isDisjoint(with: [.definition, .declaration]) {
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
                        addBase(related, to: symbol)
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
                // occurrence that neither defines nor references the witness.
                for relation in occurrence.relations where relation.roles.contains(.overrideOf) {
                    addBase(ids[relation.symbol], to: symbol)
                }
            }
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

    private mutating func addBase(_ base: SymbolID, to symbol: SymbolID) {
        if !symbols[symbol].bases.contains(base) {
            symbols[symbol].bases.append(base)
        }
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
