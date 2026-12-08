import IndexStoreReader
import SourceFacts

/// What each first-party file must import that the store records no use of: the modules of the types of its
/// declarations, whether the code writes the types or the compiler infers them, and of the conformances extensions
/// declare that its interfaces and the code it inlines into other modules use.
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
///
/// Whatever the settings and language mode, `swiftc` 6.4 also requires the file to import the module of each
/// conformance an extension declares, though not of one the type's own declaration states, that an interface it checks
/// uses, as `hasCheckedInterface(_:_:)` lists them, that a conformance the file declares takes as a type witness from an
/// associated type's default, or that code it inlines into other modules uses: it warns without the import, in the
/// Swift 6 language mode an error but for a struct's property. Elsewhere, as in a body it does not inline, a
/// compilation finds a conformance through any module it loads. The store records none of these uses: a declaration's
/// USR names the module of a conformance its generic arguments meet their requirements with only where that module
/// declares neither the type nor the protocol and the protocol is not a marker one, as `Sendable` is, and inlined code
/// records only what it names, though a literal's type can conform. So an interface counts as using every conformance
/// an extension declares of each type in it the store shows, and inlined code every one.
struct RequiredImports {
    /// For each first-party file, for each type or conformance it may need a module of, the modules one of which
    /// declares it: the file needs nothing of an import of none of them.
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
            let named = codebase.writtenTypes.namedTypes(ofTypealias: id).types.compactMap { type in
                DeclarationTypes.nominalType(model.symbols[type].info.usr)
            }
            return (Set(symbol.definingModules), Set(named))
        }
        let conformances = ExtensionConformances(codebase)
        let defaults = Self.associatedTypeDefaultConformances(codebase, conformances)

        var declaringModules = [Set<Set<ModuleID>>](repeating: [], count: codebase.files.count)
        var hasUnrecordedType = [Bool](repeating: false, count: codebase.files.count)
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            let types = DeclarationTypes.nominalTypes(ofDeclaration: symbol.info.usr)
            var modules: Set<Set<ModuleID>> = []
            if Self.requiresImports(of: id, codebase) {
                modules = Set(types?.map { Set($0.modules.compactMap { moduleIDs[$0] }) } ?? [])
                // A variable with neither an initial value nor accessors writes its type in full, every typealias in
                // it named where the store records a reference.
                let declarations = codebase.declarations[id]
                if let types,
                    declarations.isEmpty
                        || declarations.contains(where: { $0.untypedInitialValue != nil || !$0.implementation.isEmpty })
                {
                    for alias in typealiases where alias.named.isSubset(of: types) {
                        modules.insert(alias.modules)
                    }
                }
                if types == nil {
                    for file in symbol.definitions.map(\.file) {
                        hasUnrecordedType[file] = true
                    }
                }
            }
            if Self.hasCheckedInterface(id, codebase) {
                if let types {
                    modules.formUnion(conformances.of(types))
                } else {
                    // The store records a reference to each type the interface writes, where the USR spells none.
                    let written = zip(symbol.definitions.filter { !$0.isImplicit }, codebase.declarations[id])
                    for (definition, declaration) in written {
                        declaringModules[definition.file].formUnion(
                            conformances.ofWritten(declaration.interface, in: definition.file, codebase))
                    }
                }
            }
            if symbol.info.kind != .protocol {
                for conformed in symbol.supertypes {
                    modules.formUnion(defaults[conformed, default: []])
                }
            }
            for file in Set(symbol.definitions.map(\.file)) {
                declaringModules[file].formUnion(modules)
            }
        }
        let inlinedDefaultArguments = Self.inlinedDefaultArguments(codebase)
        for (file, facts) in codebase.files.enumerated() {
            // The store defines no symbol in code, but a local function's parameters: a local type and its members.
            for declaration in facts.declarations where declaration.scope == .inCode {
                if declaration.kind != .variable || declaration.parent.map({ facts.declarations[$0].isType }) == true {
                    declaringModules[file].formUnion(conformances.ofWritten(declaration.interface, in: file, codebase))
                }
            }
            let inlinedCode = Self.inlinedCode(facts, defaultArguments: inlinedDefaultArguments[file])
            if !inlinedCode.isEmpty {
                declaringModules[file].formUnion(conformances.all)
            }
            if Self.hasUnrecordedType(
                facts, inlinedCode: inlinedCode, inlinedDefaultArguments: inlinedDefaultArguments[file])
            {
                hasUnrecordedType[file] = true
            }
            declaringModules[file].remove([])
        }
        self.declaringModules = declaringModules
        self.hasUnrecordedType = hasUnrecordedType
    }

    /// Whether the compiler checks the conformances the interface of `symbol` uses: a type's, an extension's or a
    /// protocol's, of any access; a struct's stored property's; and a function's, initializer's, subscript's, enum
    /// case's, variable's, typealias's or associated type's that code inlined into other modules can use or that
    /// witnesses a protocol's requirement, as a type witness does. An internal function's, typealias's or class's
    /// property's it does not.
    private static func hasCheckedInterface(_ symbol: SymbolID, _ codebase: Codebase) -> Bool {
        let symbols = codebase.model.symbols
        switch symbols[symbol].info.kind {
        case .struct, .class, .enum, .protocol, .extension:
            return true
        case .function, .instanceMethod, .classMethod, .staticMethod, .constructor, .enumConstant, .variable,
            .instanceProperty, .classProperty, .staticProperty, .typealias:
            return !symbols[symbol].isAccessor && symbols[symbol].info.subkind != .swiftGenericTypeParam
                && (requiresImports(of: symbol, codebase) || isUsableByInlinedCode(symbol, codebase)
                    || symbols[symbol].bases.contains { base in
                        symbols[base].parent.map { symbols[$0].info.kind == .protocol } == true
                    })
        default:
            return false
        }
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

    /// For each protocol, the conformances the defaults of its associated types, and of those of each protocol it
    /// refines, can use: those a type witness of a conformance to it can take.
    private static func associatedTypeDefaultConformances(
        _ codebase: Codebase, _ conformances: ExtensionConformances
    ) -> [SymbolID: Set<Set<ModuleID>>] {
        let symbols = codebase.model.symbols
        var declared: [SymbolID: Set<Set<ModuleID>>] = [:]
        for (protocolID, associatedTypes) in codebase.model.associatedTypes() {
            for associatedType in associatedTypes
            where codebase.declarations[associatedType].contains(where: { $0.typeRange != nil }) {
                declared[protocolID, default: []].formUnion(conformances.ofWrittenType(associatedType, codebase))
            }
        }
        var defaults: [SymbolID: Set<Set<ModuleID>>] = [:]
        for protocolID in symbols.indices where symbols[protocolID].info.kind == .protocol {
            var seen: Set<SymbolID> = [protocolID]
            var pending = [protocolID]
            while let current = pending.popLast() {
                defaults[protocolID, default: []].formUnion(declared[current, default: []])
                for refined in symbols[current].supertypes where seen.insert(refined).inserted {
                    pending.append(refined)
                }
            }
        }
        return defaults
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

    /// The code of the file the compiler inlines into other modules: the bodies of the declarations that inline theirs,
    /// the initial values and accessors of a `@frozen` type's properties, and `defaultArguments`.
    private static func inlinedCode(_ facts: FileFacts, defaultArguments: [Range<Position>]) -> [Range<Position>] {
        let declarations = facts.declarations
        var inlined = defaultArguments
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
        return inlined
    }

    /// Whether the file declares what the compiler requires its type's modules imported for where the store records
    /// no type: a property of a struct declared in code, which the store records nothing of, and a local variable or a
    /// closure in `inlinedCode`. A variable with neither an initial value nor accessors writes its type in full, and a
    /// static property's type needs no import.
    private static func hasUnrecordedType(
        _ facts: FileFacts, inlinedCode: [Range<Position>], inlinedDefaultArguments: [Range<Position>]
    ) -> Bool {
        let declarations = facts.declarations
        func isInlined(_ position: Position) -> Bool {
            inlinedCode.contains { $0.contains(position) }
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

/// The conformances extensions declare, by the modules that declare each.
private struct ExtensionConformances {
    /// For each type an extension declares a conformance of, for each such extension, the modules one of which
    /// declares it.
    let byType: [NominalType: Set<Set<ModuleID>>]
    /// Those of every type, all code inlined into other modules can use.
    let all: Set<Set<ModuleID>>
    /// Those of the types no record the scan reads defines, which a typealias outside the files it reads can name.
    let ofUnreadTypes: Set<Set<ModuleID>>
    /// Those of `Array`, `Dictionary` and `Optional`, which a type written in sugar names where the store records no
    /// reference.
    let ofSugaredTypes: Set<Set<ModuleID>>

    init(_ codebase: Codebase) {
        let symbols = codebase.model.symbols
        var byType: [NominalType: Set<Set<ModuleID>>] = [:]
        var ofUnreadTypes = Set<Set<ModuleID>>()
        for (type, extensions) in codebase.writtenTypes.conformingExtensions {
            let modules = Set(extensions.map { Set(symbols[$0].definingModules) })
            if let nominal = DeclarationTypes.nominalType(symbols[type].info.usr) {
                byType[nominal, default: []].formUnion(modules)
            }
            if !symbols[type].isDefined {
                ofUnreadTypes.formUnion(modules)
            }
        }
        self.byType = byType
        all = Set(byType.values.joined())
        self.ofUnreadTypes = ofUnreadTypes
        ofSugaredTypes = Set(
            ["Sa", "SD", "Sq"].flatMap { byType[NominalType(name: $0, modules: ["Swift"]), default: []] })
    }

    /// Those of `types`.
    func of(_ types: Set<NominalType>) -> Set<Set<ModuleID>> {
        types.reduce(into: []) { $0.formUnion(byType[$1, default: []]) }
    }

    /// Those the type the typealias `symbol` names, or the associated type `symbol` defaults to, can use, as
    /// `ofWritten(_:in:_:)` reads them.
    func ofWrittenType(_ symbol: SymbolID, _ codebase: Codebase) -> Set<Set<ModuleID>> {
        of(codebase.writtenTypes.namedTypes(ofTypealias: symbol), codebase)
    }

    /// Those what `ranges` of `file` writes can use: those of the types the store records a reference to there, through
    /// typealiases; where it names one, of those sugar can name with it; and where it names a typealias outside the
    /// files the scan reads, of every type no record the scan reads defines.
    func ofWritten(_ ranges: [Range<Position>], in file: FileID, _ codebase: Codebase) -> Set<Set<ModuleID>> {
        of(codebase.writtenTypes.namedTypes(in: ranges, of: file), codebase)
    }

    private func of(_ named: WrittenTypes.NamedTypes, _ codebase: Codebase) -> Set<Set<ModuleID>> {
        let symbols = codebase.model.symbols
        let types = Set(named.types.compactMap { DeclarationTypes.nominalType(symbols[$0].info.usr) })
        return of(types).union(named.types.isEmpty ? [] : ofSugaredTypes)
            .union(named.typealiases.contains { !symbols[$0].isDefined } ? ofUnreadTypes : [])
    }
}

extension Declaration {
    /// What it writes for its interface: its text but its implementation, its parameters' default values, the initial
    /// value of a variable whose type is not written, and the name of the type an extension extends, whose conformances
    /// extending it uses none of.
    fileprivate var interface: [Range<Position>] {
        var cuts = implementation + parameters.compactMap(\.defaultValue) + [untypedInitialValue].compactMap(\.self)
        if kind == .extension {
            cuts.append(namePosition..<Position(line: namePosition.line, column: namePosition.column + 1))
        }
        cuts.sort { $0.lowerBound < $1.lowerBound }
        var pieces: [Range<Position>] = []
        var start = range.lowerBound
        for cut in cuts where cut.lowerBound >= start {
            pieces.append(start..<cut.lowerBound)
            start = cut.upperBound
        }
        return pieces + [start..<range.upperBound]
    }

    fileprivate var isType: Bool {
        [.class, .struct, .enum, .actor, .protocol, .extension].contains(kind)
    }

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
