import IndexStoreReader
import SourceFacts

/// The types of the declarations of each first-party file whose modules the compiler requires the file to import,
/// whether the code writes the types or the compiler infers them.
///
/// Without `MemberImportVisibility`, `swiftc` 6.4 requires an import of the module of each type named in the type of a
/// struct's stored instance property, unless the module is built with library evolution and the struct is not
/// `@frozen`; of a variable `public` or `@usableFromInline` in effect; and of a local variable or a closure in code it
/// inlines into other modules: the body of an `@inlinable`, `@_alwaysEmitIntoClient`, `@_transparent`,
/// `@backDeployed` or `@export(implementation)` declaration, or the initial value of a `@frozen` type's property.
/// Without one, it warns, in the Swift 6 language mode an error for all but the struct's property. With
/// `MemberImportVisibility` it requires none, and the store shows neither setting, so every such declaration counts.
struct TypeImports {
    /// For each first-party file, each type it needs a module of: the modules one of which declares it, by name.
    let declaringModules: [[Set<String>]]
    /// For each first-party file, whether it declares one of these whose type the store does not record: a property of
    /// a local struct, a local variable or a closure in inlined code, or a variable whose USR spells no type the scan
    /// reads, as an `@objc` one's does not.
    let hasUnrecordedType: [Bool]

    init(_ codebase: Codebase) {
        let model = codebase.model
        var declaringModules = [[Set<String>]](repeating: [], count: codebase.files.count)
        var hasUnrecordedType = codebase.files.map(Self.hasUnrecordedType)
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && Self.requiresImports(of: id, codebase) {
            let types = VariableTypes.declaringModules(ofVariable: symbol.info.usr)
            for file in Set(symbol.definitions.map(\.file)) {
                if let types {
                    declaringModules[file] += types
                } else {
                    hasUnrecordedType[file] = true
                }
            }
        }
        self.declaringModules = declaringModules
        self.hasUnrecordedType = hasUnrecordedType
    }

    /// Whether `symbol` is a variable whose type's modules a file declaring it must import: a struct's instance
    /// property, or one written `public`, `open` or `@usableFromInline`, or with no access level in a `public`
    /// extension, whatever the levels around it.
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
        let written = zip(model.symbols[symbol].definitions.filter { !$0.isImplicit }, codebase.declarations[symbol])
        return written.contains { definition, declaration in
            if declaration.modifiers.contains(where: { ["public", "open"].contains($0.name) && $0.detail == nil })
                || declaration.attributes.contains(where: { $0.name == "usableFromInline" })
            {
                return true
            }
            let levels = ["private", "fileprivate", "internal", "package", "public", "open"]
            guard !declaration.modifiers.contains(where: { levels.contains($0.name) && $0.detail == nil }),
                let parent = declaration.parent
            else {
                return false
            }
            let around = codebase.files[definition.file].declarations[parent]
            return around.kind == .extension && around.modifiers.contains { $0.name == "public" }
        }
    }

    /// Whether the file declares what the compiler requires its type's modules imported for where the store records
    /// no type: a property of a struct declared in code, which the store records nothing of, and a local variable or a
    /// closure in code inlined into other modules. A variable with neither an initial value nor accessors writes its
    /// type in full, and a static property's type needs no import.
    private static func hasUnrecordedType(_ facts: FileFacts) -> Bool {
        let declarations = facts.declarations
        var inlined: [Range<Position>] = []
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
        return facts.closures.contains(where: isInlined)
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

extension Attribute {
    /// Whether it makes the compiler emit the declaration's body into the modules that call it.
    fileprivate var inlinesBody: Bool {
        ["inlinable", "_alwaysEmitIntoClient", "_transparent", "backDeployed", "_backDeploy"].contains(name)
            || (name == "export" && arguments == "implementation")
    }
}
