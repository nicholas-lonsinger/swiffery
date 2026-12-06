/// libIndexStore's `indexstore_symbol_kind_t`, keeping any value a newer library adds.
public struct SymbolKind: RawRepresentable, Sendable, Hashable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let unknown = Self(rawValue: 0)
    public static let module = Self(rawValue: 1)
    public static let namespace = Self(rawValue: 2)
    public static let namespaceAlias = Self(rawValue: 3)
    public static let macro = Self(rawValue: 4)
    public static let `enum` = Self(rawValue: 5)
    public static let `struct` = Self(rawValue: 6)
    public static let `class` = Self(rawValue: 7)
    public static let `protocol` = Self(rawValue: 8)
    public static let `extension` = Self(rawValue: 9)
    public static let union = Self(rawValue: 10)
    public static let `typealias` = Self(rawValue: 11)
    public static let function = Self(rawValue: 12)
    public static let variable = Self(rawValue: 13)
    public static let field = Self(rawValue: 14)
    public static let enumConstant = Self(rawValue: 15)
    public static let instanceMethod = Self(rawValue: 16)
    public static let classMethod = Self(rawValue: 17)
    public static let staticMethod = Self(rawValue: 18)
    public static let instanceProperty = Self(rawValue: 19)
    public static let classProperty = Self(rawValue: 20)
    public static let staticProperty = Self(rawValue: 21)
    public static let constructor = Self(rawValue: 22)
    public static let destructor = Self(rawValue: 23)
    public static let conversionFunction = Self(rawValue: 24)
    public static let parameter = Self(rawValue: 25)
    public static let using = Self(rawValue: 26)
    public static let concept = Self(rawValue: 27)
    public static let commentTag = Self(rawValue: 1000)
}

/// libIndexStore's `indexstore_symbol_subkind_t`, keeping any value a newer library adds.
public struct SymbolSubkind: RawRepresentable, Sendable, Hashable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let none = Self(rawValue: 0)
    public static let cxxCopyConstructor = Self(rawValue: 1)
    public static let cxxMoveConstructor = Self(rawValue: 2)
    public static let accessorGetter = Self(rawValue: 3)
    public static let accessorSetter = Self(rawValue: 4)
    public static let usingTypename = Self(rawValue: 5)
    public static let usingValue = Self(rawValue: 6)
    public static let usingEnum = Self(rawValue: 7)
    public static let swiftAccessorWillSet = Self(rawValue: 1000)
    public static let swiftAccessorDidSet = Self(rawValue: 1001)
    public static let swiftAccessorAddressor = Self(rawValue: 1002)
    public static let swiftAccessorMutableAddressor = Self(rawValue: 1003)
    public static let swiftExtensionOfStruct = Self(rawValue: 1004)
    public static let swiftExtensionOfClass = Self(rawValue: 1005)
    public static let swiftExtensionOfEnum = Self(rawValue: 1006)
    public static let swiftExtensionOfProtocol = Self(rawValue: 1007)
    public static let swiftPrefixOperator = Self(rawValue: 1008)
    public static let swiftPostfixOperator = Self(rawValue: 1009)
    public static let swiftInfixOperator = Self(rawValue: 1010)
    public static let swiftSubscript = Self(rawValue: 1011)
    public static let swiftAssociatedType = Self(rawValue: 1012)
    public static let swiftGenericTypeParam = Self(rawValue: 1013)
    public static let swiftAccessorRead = Self(rawValue: 1014)
    public static let swiftAccessorModify = Self(rawValue: 1015)
    public static let swiftAccessorInit = Self(rawValue: 1016)
    public static let swiftAccessorBorrow = Self(rawValue: 1017)
    public static let swiftAccessorMutate = Self(rawValue: 1018)
}

/// libIndexStore's `indexstore_symbol_language_t`, keeping any value a newer library adds.
public struct SymbolLanguage: RawRepresentable, Sendable, Hashable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let c = Self(rawValue: 0)
    public static let objectiveC = Self(rawValue: 1)
    public static let cxx = Self(rawValue: 2)
    public static let swift = Self(rawValue: 100)
}

/// libIndexStore's `indexstore_symbol_property_t`, keeping any bit a newer library adds.
///
/// Bits 17–19 hold a Swift access level as one value, not as flags.
public struct SymbolProperties: OptionSet, Sendable, Hashable {
    public let rawValue: UInt64

    public init(rawValue: UInt64) {
        self.rawValue = rawValue
    }

    public static let generic = Self(rawValue: 1 << 0)
    public static let templatePartialSpecialization = Self(rawValue: 1 << 1)
    public static let templateSpecialization = Self(rawValue: 1 << 2)
    public static let unitTest = Self(rawValue: 1 << 3)
    public static let ibAnnotated = Self(rawValue: 1 << 4)
    public static let ibOutletCollection = Self(rawValue: 1 << 5)
    public static let gkInspectable = Self(rawValue: 1 << 6)
    public static let local = Self(rawValue: 1 << 7)
    public static let protocolInterface = Self(rawValue: 1 << 8)
    public static let swiftAsync = Self(rawValue: 1 << 16)
}

/// libIndexStore's `indexstore_symbol_role_t`, keeping any bit a newer library adds.
public struct SymbolRoles: OptionSet, Sendable, Hashable {
    public let rawValue: UInt64

    public init(rawValue: UInt64) {
        self.rawValue = rawValue
    }

    public static let declaration = Self(rawValue: 1 << 0)
    public static let definition = Self(rawValue: 1 << 1)
    public static let reference = Self(rawValue: 1 << 2)
    public static let read = Self(rawValue: 1 << 3)
    public static let write = Self(rawValue: 1 << 4)
    public static let call = Self(rawValue: 1 << 5)
    public static let dynamic = Self(rawValue: 1 << 6)
    public static let addressOf = Self(rawValue: 1 << 7)
    public static let implicit = Self(rawValue: 1 << 8)
    public static let undefinition = Self(rawValue: 1 << 19)
    public static let nameReference = Self(rawValue: 1 << 20)

    public static let childOf = Self(rawValue: 1 << 9)
    public static let baseOf = Self(rawValue: 1 << 10)
    public static let overrideOf = Self(rawValue: 1 << 11)
    public static let receivedBy = Self(rawValue: 1 << 12)
    public static let calledBy = Self(rawValue: 1 << 13)
    public static let extendedBy = Self(rawValue: 1 << 14)
    public static let accessorOf = Self(rawValue: 1 << 15)
    public static let containedBy = Self(rawValue: 1 << 16)
    public static let ibTypeOf = Self(rawValue: 1 << 17)
    public static let specializationOf = Self(rawValue: 1 << 18)
}
