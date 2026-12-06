/// What a read took from an index store.
public struct IndexStoreContents: Sendable, Hashable {
    /// Every unit in the store, sorted by name.
    public let units: [IndexUnit]
    /// Each record the units depend on, once, sorted by name, less any the read skipped as system records.
    public let records: [IndexRecord]
}

/// What one compilation of one file, or of one module, wrote to the store.
public struct IndexUnit: Sendable, Hashable {
    public let name: String
    public let moduleName: String
    /// The compiled source file; `nil` for a unit without one, such as a module's.
    public let mainFile: String?
    public let outputFile: String
    /// The target triple.
    public let target: String
    public let workingDirectory: String
    public let isSystem: Bool
    /// Sorted by kind, name, file path, module name, then system flag.
    public let dependencies: [UnitDependency]
}

/// A unit, record or file that a unit depends on.
public struct UnitDependency: Sendable, Hashable {
    public let kind: Kind
    /// The unit's or record's name; empty for a file, and for a module the compilation did not index.
    public let name: String
    public let filePath: String
    public let moduleName: String
    public let isSystem: Bool

    /// libIndexStore's `indexstore_unit_dependency_kind_t`, keeping any value a newer library adds.
    public struct Kind: RawRepresentable, Sendable, Hashable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        public static let unit = Self(rawValue: 1)
        public static let record = Self(rawValue: 2)
        public static let file = Self(rawValue: 3)
    }
}

/// The symbols one source file declares or uses, and where it does.
public struct IndexRecord: Sendable, Hashable {
    public let name: String
    /// Sorted by USR, name, kind, subkind, language, then properties; no two are equal.
    public let symbols: [IndexSymbol]
    /// Sorted by line, column, symbol, roles, then relations.
    public let occurrences: [SymbolOccurrence]
}

public struct IndexSymbol: Sendable, Hashable {
    public let usr: String
    public let name: String
    public let kind: SymbolKind
    public let subkind: SymbolSubkind
    public let properties: SymbolProperties
    public let language: SymbolLanguage
}

public struct SymbolOccurrence: Sendable, Hashable {
    /// The symbol's index in its record's `symbols`.
    public let symbol: Int
    public let roles: SymbolRoles
    /// The line, counting from 1.
    public let line: Int
    /// The column, counting from 1 in UTF-8 bytes from the start of the line: a tab is 1, `é` is 2.
    public let column: Int
    /// Sorted by symbol, then roles.
    public let relations: [SymbolRelation]
}

public struct SymbolRelation: Sendable, Hashable {
    /// The related symbol's index in its record's `symbols`.
    public let symbol: Int
    public let roles: SymbolRoles
}
