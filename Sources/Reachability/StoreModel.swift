import Foundation
import IndexStoreReader

typealias SymbolID = Int
typealias RecordID = Int
typealias ModuleID = Int

/// What one index store records about the first-party code under a root.
///
/// A symbol is any declaration a first-party record defines or names. Only the Swift declarations those records
/// define are *defined* here; every other symbol — a system or package declaration, or one written in another
/// language — is outside the analyzed code.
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
        /// The superclass and protocols a type or an extension declares.
        fileprivate(set) var supertypes: [SymbolID] = []
        /// The declarations it overrides or witnesses, whether recorded at its definition or at a conformance
        /// declared apart from it.
        fileprivate(set) var bases: [SymbolID] = []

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

    struct Definition {
        let location: Location
        let isImplicit: Bool
    }

    /// A first-party record: the file it indexes, relative to the root, and the modules whose units name it.
    struct Record {
        let path: String
        let modules: [ModuleID]
    }

    /// An occurrence of `target` that a relation attributes to `user`: a reference written in a declaration, a
    /// supertype or protocol a type or extension declares (`baseOf`), or the type an extension extends (`extendedBy`).
    struct Use {
        let user: SymbolID
        let target: SymbolID
    }

    /// A reference that no relation attributes to a declaration.
    struct UnattributedReference {
        let target: SymbolID
        let location: Location
    }

    private(set) var symbols: [Symbol] = []
    private(set) var records: [Record] = []
    /// The first-party modules, sorted by name.
    let modules: [String]
    /// The first-party modules each first-party module depends on.
    let dependencies: [[ModuleID]]
    private(set) var uses: [Use] = []
    private(set) var unattributedReferences: [UnattributedReference] = []
    private var symbolIDs: [String: SymbolID] = [:]

    /// The model of the first-party code `tree` holds, from the units of `contents` whose main file still exists and
    /// the first-party records they name.
    init(store contents: IndexStoreContents, tree: SourceTree) {
        var paths = FirstPartyPaths(tree: tree)
        var recordModules: [String: (path: String, modules: Set<String>)] = [:]
        var moduleDependencies: [String: Set<String>] = [:]
        // An incremental build keeps the unit and record of a file it no longer compiles.
        let units = contents.units.filter { $0.mainFile.map { FileManager.default.fileExists(atPath: $0) } ?? true }
        for unit in units where !unit.isSystem {
            guard let mainFile = unit.mainFile, paths.firstPartyPath(of: mainFile) != nil else {
                continue
            }
            var dependencies = moduleDependencies[unit.moduleName, default: []]
            for dependency in unit.dependencies {
                if dependency.kind == .unit {
                    dependencies.insert(dependency.moduleName)
                } else if dependency.kind == .record, !dependency.isSystem,
                    let path = paths.firstPartyPath(of: dependency.filePath)
                {
                    recordModules[dependency.name, default: (path, [])].modules.insert(unit.moduleName)
                }
            }
            moduleDependencies[unit.moduleName] = dependencies
        }

        let modules = moduleDependencies.keys.sorted()
        let moduleIDs = Dictionary(uniqueKeysWithValues: modules.enumerated().map { ($1, $0) })
        self.modules = modules
        dependencies = modules.indices.map { module in
            moduleDependencies[modules[module]]!.compactMap { moduleIDs[$0] }.filter { $0 != module }.sorted()
        }
        for record in contents.records {
            guard let (path, names) = recordModules[record.name] else {
                continue
            }
            records.append(Record(path: path, modules: names.map { moduleIDs[$0]! }.sorted()))
            add(record, as: records.count - 1)
        }
    }

    private mutating func add(_ record: IndexRecord, as recordID: RecordID) {
        var ids: [SymbolID] = []
        for symbol in record.symbols {
            ids.append(intern(symbol))
        }
        for occurrence in record.occurrences {
            let symbol = ids[occurrence.symbol]
            let location = Location(record: recordID, line: occurrence.line, column: occurrence.column)
            if !occurrence.roles.isDisjoint(with: [.definition, .declaration]) {
                guard record.symbols[occurrence.symbol].language == .swift else {
                    continue
                }
                symbols[symbol].definitions.append(
                    Definition(location: location, isImplicit: occurrence.roles.contains(.implicit)))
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
                var isAttributed = false
                for relation in occurrence.relations
                where !relation.roles.isDisjoint(with: [.containedBy, .calledBy, .baseOf, .extendedBy]) {
                    let user = ids[relation.symbol]
                    uses.append(Use(user: user, target: symbol))
                    if relation.roles.contains(.extendedBy) {
                        symbols[user].extendedType = symbol
                    }
                    if relation.roles.contains(.baseOf) {
                        symbols[user].supertypes.append(symbol)
                    }
                    isAttributed = true
                }
                if !isAttributed {
                    unattributedReferences.append(UnattributedReference(target: symbol, location: location))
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

    mutating func firstPartyPath(of path: String) -> String? {
        if let answer = answers[path] {
            return answer
        }
        let answer = tree.firstPartyPath(of: path)
        answers[path] = answer
        return answer
    }
}
