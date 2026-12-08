import IndexStoreReader
import SourceFacts

/// The types of the declarations of each first-party file whose modules the compiler requires the file to import,
/// whether the code writes the types or the compiler infers them.
///
/// Without `MemberImportVisibility`, `swiftc` 6.4 requires the file to import the module of each type named in the
/// type of a struct's stored instance property, unless the module is built with library evolution and the struct is
/// not `@frozen`; of a variable code inlined into other modules can use; and of a local variable or a closure in code
/// it inlines into other modules: the body of an `@inlinable`, `@_alwaysEmitIntoClient`, `@_transparent`,
/// `@backDeployed` or `@export(implementation)` declaration, a default argument of a function, initializer, subscript
/// or enum case that code can use, or the initial value of a `@frozen` type's property. Where the type is spelled
/// through a typealias, it requires the typealias's module, and the modules of its generic arguments, instead of the
/// modules of the type the typealias names. Without one, it warns, in the Swift 6 language mode an error for all but
/// the struct's property. With `MemberImportVisibility` it requires none, and the store shows neither setting, so
/// every such declaration counts.
struct TypeImports {
    /// For each first-party file, for each type it may need a module of, the modules one of which declares it: the
    /// file needs nothing of an import of none of them.
    let declaringModules: [Set<Set<ModuleID>>]
    /// For each first-party file, whether it declares one of these whose type the store does not record: a property of
    /// a local struct, a local variable or a closure in inlined code, or a variable whose USR spells no type the scan
    /// reads, as an `@objc` one's does not.
    let hasUnrecordedType: [Bool]

    init(_ codebase: Codebase) {
        let model = codebase.model
        let moduleIDs = Dictionary(uniqueKeysWithValues: model.modules.enumerated().map { ($1, $0) })
        // A typealias can spell any part of a variable's type that names every type its own written type names.
        let typealiases = model.symbols.indices.compactMap { id -> (modules: Set<ModuleID>, named: Set<NominalType>)? in
            let symbol = model.symbols[id]
            guard symbol.isDefined, symbol.info.kind == .typealias, symbol.info.subkind == .none else {
                return nil
            }
            let named = codebase.writtenTypes.namedTypes(ofTypealias: id).compactMap { type in
                VariableTypes.nominalType(model.symbols[type].info.usr)
            }
            return (Set(symbol.definingModules), Set(named))
        }
        var declaringModules = [Set<Set<ModuleID>>](repeating: [], count: codebase.files.count)
        var hasUnrecordedType = [Bool](repeating: false, count: codebase.files.count)
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && Self.requiresImports(of: id, codebase) {
            let types = VariableTypes.nominalTypes(ofVariable: symbol.info.usr)
            var modules = Set(types?.map { Set($0.modules.compactMap { moduleIDs[$0] }) } ?? [])
            // A variable with neither an initial value nor accessors writes its type in full, every typealias in it
            // named where the store records a reference.
            let declarations = codebase.declarations[id]
            if let types,
                declarations.isEmpty
                    || declarations.contains(where: { $0.untypedInitialValue != nil || !$0.implementation.isEmpty })
            {
                for alias in typealiases where alias.named.isSubset(of: types) {
                    modules.insert(alias.modules)
                }
            }
            modules.remove([])
            for file in Set(symbol.definitions.map(\.file)) {
                if types == nil {
                    hasUnrecordedType[file] = true
                }
                declaringModules[file].formUnion(modules)
            }
        }
        let inlinedDefaultArguments = Self.inlinedDefaultArguments(codebase)
        for (file, facts) in codebase.files.enumerated()
        where Self.hasUnrecordedType(facts, inlinedDefaultArguments: inlinedDefaultArguments[file]) {
            hasUnrecordedType[file] = true
        }
        self.declaringModules = declaringModules
        self.hasUnrecordedType = hasUnrecordedType
    }

    /// Whether `symbol` is a variable whose type's modules a file declaring it must import: a struct's instance
    /// property, or one code inlined into other modules can use.
    private static func requiresImports(of symbol: SymbolID, _ codebase: Codebase) -> Bool {
        let model = codebase.model
        let info = model.symbols[symbol].info
        guard [.variable, .instanceProperty, .staticProperty, .classProperty].contains(info.kind),
            info.subkind != .swiftSubscript
        else {
            return false
        }
        if info.kind == .instanceProperty, let parent = model.symbols[symbol].parent,
            model.symbols[parent].info.kind == .struct
        {
            return true
        }
        return isUsableByInlinedCode(symbol, codebase)
    }

    /// Whether code the compiler inlines into other modules can use `symbol`: it is `public` or `open`, by its own
    /// keyword or, without one, by that of the extension it is a member of; or it is `@usableFromInline`, `@inlinable`
    /// or `@_alwaysEmitIntoClient`; or it is an enum case or a protocol requirement; and so is each type around it, one
    /// of another module being `public`.
    private static func isUsableByInlinedCode(_ symbol: SymbolID, _ codebase: Codebase) -> Bool {
        let symbols = codebase.model.symbols
        var current = symbol
        while symbols[current].isDefined {
            let declarations = codebase.declarations[current]
            let parent = symbols[current].parent
            let parentKind = parent.map { symbols[$0].info.kind }
            let ownLevel = declarations.first?.accessLevel
            let level =
                ownLevel
                ?? parent.flatMap { parentKind == .extension ? codebase.declarations[$0].first?.accessLevel : nil }
            let isUsable =
                ["public", "open"].contains(level)
                || ownLevel == nil && (symbols[current].info.kind == .enumConstant || parentKind == .protocol)
                || declarations.contains { $0.attributes.contains { Self.usableByInlinedCode.contains($0.name) } }
            guard isUsable, let parent else {
                return isUsable
            }
            switch parentKind {
            case .extension?:
                guard let extended = symbols[parent].extendedType else {
                    return true
                }
                current = extended
            case .struct?, .class?, .enum?, .protocol?:
                current = parent
            default:
                return false
            }
        }
        return true
    }

    /// The attributes that let code the compiler inlines into other modules use what they are written on.
    private static let usableByInlinedCode: Set<String> = ["usableFromInline", "inlinable", "_alwaysEmitIntoClient"]

    /// For each first-party file, the default arguments it writes that the compiler inlines into other modules: those
    /// of the functions, initializers, subscripts and enum cases code inlined into other modules can use.
    private static func inlinedDefaultArguments(_ codebase: Codebase) -> [[Range<Position>]] {
        let model = codebase.model
        var inlined = [[Range<Position>]](repeating: [], count: codebase.files.count)
        for (id, symbol) in model.symbols.enumerated()
        where codebase.declarations[id].contains(where: { $0.parameters.contains { $0.defaultValue != nil } })
            && isUsableByInlinedCode(id, codebase)
        {
            for (definition, declaration) in zip(
                symbol.definitions.filter { !$0.isImplicit }, codebase.declarations[id])
            {
                inlined[definition.file] += declaration.parameters.compactMap(\.defaultValue)
            }
        }
        return inlined
    }

    /// Whether the file declares what the compiler requires its type's modules imported for where the store records
    /// no type: a property of a struct declared in code, which the store records nothing of, and a local variable or a
    /// closure in code inlined into other modules. A variable with neither an initial value nor accessors writes its
    /// type in full, and a static property's type needs no import.
    private static func hasUnrecordedType(_ facts: FileFacts, inlinedDefaultArguments: [Range<Position>]) -> Bool {
        let declarations = facts.declarations
        var inlined = inlinedDefaultArguments
        for declaration in declarations {
            if declaration.attributes.contains(where: \.inlinesBody) {
                inlined += declaration.implementation
            }
            if declaration.kind == .variable, let parent = declaration.parent,
                declarations[parent].attributes.contains(where: { $0.name == "frozen" })
            {
                inlined += declaration.implementation + [declaration.untypedInitialValue].compactMap(\.self)
            }
        }
        func isInlined(_ position: Position) -> Bool {
            inlined.contains { $0.contains(position) }
        }
        // A closure that is a default argument's whole value has the parameter's type, which the code writes.
        return facts.closures.contains { isInlined($0.lowerBound) && !inlinedDefaultArguments.contains($0) }
            || declarations.contains { declaration in
                guard declaration.kind == .variable, !declaration.modifiers.contains(where: { $0.name == "static" }),
                    declaration.untypedInitialValue != nil || !declaration.implementation.isEmpty
                else {
                    return false
                }
                if let parent = declaration.parent, declarations[parent].kind == .struct, declarations[parent].isLocal {
                    return true
                }
                return declaration.isLocal && isInlined(declaration.namePosition)
            }
    }
}

extension Declaration {
    /// The access level its own keyword gives it, as `public`; `nil` for none.
    fileprivate var accessLevel: String? {
        modifiers.first { $0.detail == nil && Self.accessLevels.contains($0.name) }?.name
    }

    private static let accessLevels: Set<String> = ["private", "fileprivate", "internal", "package", "public", "open"]
}

extension Attribute {
    /// Whether it makes the compiler emit the declaration's body into the modules that call it.
    fileprivate var inlinesBody: Bool {
        ["inlinable", "_alwaysEmitIntoClient", "_transparent", "backDeployed", "_backDeploy"].contains(name)
            || (name == "export" && arguments == "implementation")
    }
}
