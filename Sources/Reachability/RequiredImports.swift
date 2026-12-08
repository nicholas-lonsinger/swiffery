import IndexStoreReader
import SourceFacts

/// What each first-party file must import that the store records no use of: the modules of the types of its
/// declarations, whether the code writes the types or the compiler infers them, and of the conformances extensions
/// declare that its interfaces and the code it inlines into other modules can use.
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
/// uses, as `hasCheckedInterface(_:_:)` lists them, that an associated type's requirement checks of a type witness a
/// conformance the file declares takes, or that code it inlines into other modules uses: it warns without the import,
/// in the Swift 6 language mode an error but for a struct's property. Elsewhere, as in a body it does not inline, a
/// compilation finds a conformance through any module it loads. The store records none of these uses, so each counts
/// as using every conformance an extension declares of each type it can give a value of, as `Producible` holds them,
/// a class's superclasses' included.
struct RequiredImports {
    /// For each first-party file, for each type or conformance it may need a module of, the modules one of which
    /// declares it: the file needs nothing of an import of none of them.
    let declaringModules: [Set<Set<ModuleID>>]
    /// For each first-party file, what its compiled code declares of these whose type the store does not record: a
    /// property of a local struct, a local variable or a closure in inlined code, or a variable whose USR spells no
    /// type the scan reads, as an `@objc` one's does not.
    let unrecordedTypes: [Set<Blocker>]

    init(_ codebase: Codebase) {
        let model = codebase.model
        let moduleIDs = Dictionary(uniqueKeysWithValues: model.modules.enumerated().map { ($1, $0) })
        var reading = Reading(codebase)
        // A typealias can spell any part of a variable's type that names every type its own written type names.
        let typealiases = model.symbols.indices.compactMap { id -> (modules: Set<ModuleID>, named: Set<NominalType>)? in
            let symbol = model.symbols[id]
            guard symbol.isDefined, symbol.info.kind == .typealias, symbol.info.subkind == .none else {
                return nil
            }
            var named: Set<NominalType> = []
            for type in codebase.writtenTypes.namedTypes(ofTypealias: id) {
                if let nominal = reading.nominalType(of: type) {
                    named.insert(nominal)
                }
            }
            return (Set(symbol.definingModules), named)
        }
        let conformances = ExtensionConformances(codebase, &reading)
        let defaults = Self.associatedTypeDefaultConformances(codebase, conformances, &reading)

        var declaringModules = [Set<Set<ModuleID>>](repeating: [], count: codebase.files.count)
        var unrecordedTypes = [Set<Blocker>](repeating: [], count: codebase.files.count)
        func unrecordedType(_ subject: String, at position: Position, in file: FileID) {
            if codebase.isCompiled(at: position, in: file) {
                unrecordedTypes[file].insert(
                    Blocker(
                        place: PathPosition(path: model.files[file].path, position),
                        subject: "\(subject), whose type the store does not record"))
            }
        }
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            var modules: Set<Set<ModuleID>> = []
            if Self.requiresImports(of: id, codebase) {
                let types = reading.declarationType(of: id)?.types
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
                    for definition in symbol.definitions {
                        unrecordedType(
                            codebase.subject(of: id), at: definition.location.position, in: definition.file)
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
            if Self.hasCheckedInterface(id, codebase) {
                for (definition, declaration) in codebase.writtenDefinitions(of: id) {
                    let interface = reading.interface(of: id, declaration, in: definition.file)
                    declaringModules[definition.file].formUnion(conformances.used(by: interface))
                }
            }
        }
        // A conformance takes a type witness for each associated type, from its witnesses where it states none,
        // wherever they are declared; the file that declares it uses the conformances its requirements check.
        let constraining = Self.constrainingProtocols(codebase)
        for witness in model.witnesses {
            guard let file = model.records[witness.location.record].file,
                Self.infersTypeWitness(witness.base, constraining, codebase, &reading)
            else {
                continue
            }
            declaringModules[file].formUnion(conformances.used(by: reading.type(of: witness.witness)))
        }
        let recordsOfFile = Dictionary(grouping: model.records.indices.filter { model.records[$0].file != nil }) {
            model.records[$0].file!
        }
        for (file, facts) in codebase.files.enumerated() {
            // The store defines no symbol in code, but a local function's parameters: a local type and its members.
            for declaration in facts.declarations where declaration.scope == .inCode {
                if declaration.kind != .variable || declaration.parent.map({ facts.declarations[$0].isType }) == true {
                    let interface = reading.code(
                        in: declaration.interface, of: file, but: declaration.namesUsingNoConformance)
                    declaringModules[file].formUnion(conformances.used(by: interface))
                }
            }
            func symbol(at index: Int) -> SymbolID? {
                recordsOfFile[file, default: []].lazy.compactMap { codebase.definedAt[$0][index] }.first
            }
            let inlined = Self.inlinedCode(facts, symbol: symbol(at:), codebase)
            for (index, ranges) in inlined.code {
                // Code no compilation compiled holds no symbol: whether it needs an import is undecided.
                if let symbol = symbol(at: index) {
                    let code = reading.inlinedCode(ranges, of: file, in: symbol)
                    declaringModules[file].formUnion(conformances.used(by: code))
                }
            }
            for (subject, position) in Self.unrecordedTypes(
                facts, inlined.code.values.flatMap(\.self), inlined.defaultArguments)
            {
                unrecordedType(subject, at: position, in: file)
            }
            declaringModules[file].remove([])
        }
        self.declaringModules = declaringModules
        self.unrecordedTypes = unrecordedTypes
    }

    /// Whether the compiler checks the conformances the interface of `symbol` uses: a type's, an extension's or a
    /// protocol's, of any access; a struct's stored property's; and a function's, initializer's, subscript's, enum
    /// case's, variable's, typealias's or associated type's that code inlined into other modules can use. An internal
    /// function's, typealias's or class's property's it does not.
    private static func hasCheckedInterface(_ symbol: SymbolID, _ codebase: Codebase) -> Bool {
        let symbols = codebase.model.symbols
        switch symbols[symbol].info.kind {
        case .struct, .class, .enum, .protocol, .extension:
            return true
        case .function, .instanceMethod, .classMethod, .staticMethod, .constructor, .enumConstant, .variable,
            .instanceProperty, .classProperty, .staticProperty, .typealias:
            return !symbols[symbol].isAccessor && symbols[symbol].info.subkind != .swiftGenericTypeParam
                && (requiresImports(of: symbol, codebase) || isUsableByInlinedCode(symbol, codebase))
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

    /// Whether a witness of `requirement` can be a type witness that a requirement of an associated type checks: an
    /// associated type, or a requirement whose type names one, of a protocol of `constraining` that code inlined into
    /// other modules can use, or of another module's, which the scan cannot read the requirements of.
    private static func infersTypeWitness(
        _ requirement: SymbolID, _ constraining: Set<SymbolID>, _ codebase: Codebase, _ reading: inout Reading
    ) -> Bool {
        let symbols = codebase.model.symbols
        if symbols[requirement].info.subkind != .swiftAssociatedType {
            guard let read = reading.declarationType(of: requirement), read.isRequirement, read.namesAssociatedType
            else {
                return false
            }
        }
        guard let owner = symbols[requirement].parent else {
            return true
        }
        return constraining.contains(owner) && isUsableByInlinedCode(owner, codebase)
    }

    /// The first-party protocols whose associated types a requirement constrains, as `associatedtype A: P` or `where
    /// A: P` does, its own or one a protocol that refines it states; and those that refine another module's protocol,
    /// whose requirements the scan cannot read.
    private static func constrainingProtocols(_ codebase: Codebase) -> Set<SymbolID> {
        let model = codebase.model
        let symbols = model.symbols
        // Whether the declaration states a requirement of a protocol, but by inheriting it.
        func namesProtocol(_ declaration: Declaration, in file: FileID) -> Bool {
            codebase.writtenTypes.references(in: declaration.interface, of: file).contains { reference in
                !declaration.namesUsingNoConformance.contains(reference.position)
                    && reference.targets.contains { symbols[$0].info.kind == .protocol }
            }
        }
        let associatedTypes = model.associatedTypes()
        var constraining: Set<SymbolID> = []
        for (protocolID, symbol) in symbols.enumerated() where symbol.isDefined && symbol.info.kind == .protocol {
            var refined: Set<SymbolID> = [protocolID]
            var pending = [protocolID]
            while let current = pending.popLast() {
                for supertype in symbols[current].supertypes
                where symbols[supertype].info.kind == .protocol && refined.insert(supertype).inserted {
                    pending.append(supertype)
                }
            }
            let constrains =
                refined.contains { !symbols[$0].isDefined }
                || codebase.writtenDefinitions(of: protocolID).contains { namesProtocol($1, in: $0.file) }
                || associatedTypes[protocolID, default: []].contains { associatedType in
                    codebase.writtenDefinitions(of: associatedType).contains { definition, declaration in
                        !declaration.inheritance.isEmpty || namesProtocol(declaration, in: definition.file)
                    }
                }
            if constrains {
                constraining.formUnion(refined)
            }
        }
        return constraining
    }

    /// For each protocol, the conformances the defaults of its associated types, and of those of each protocol it
    /// refines, can use: those a type witness of a conformance to it can take.
    private static func associatedTypeDefaultConformances(
        _ codebase: Codebase, _ conformances: ExtensionConformances, _ reading: inout Reading
    ) -> [SymbolID: Set<Set<ModuleID>>] {
        let symbols = codebase.model.symbols
        var declared: [SymbolID: Set<Set<ModuleID>>] = [:]
        for (protocolID, associatedTypes) in codebase.model.associatedTypes() {
            for associatedType in associatedTypes
            where codebase.declarations[associatedType].contains(where: { $0.typeRange != nil }) {
                declared[protocolID, default: []].formUnion(conformances.used(by: reading.type(of: associatedType)))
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

    /// The code of the file the compiler inlines into other modules, by the declaration it belongs to, by index in the
    /// file's declarations: the bodies of the declarations that inline theirs, the initial values and accessors of a
    /// `@frozen` type's properties, and the default arguments of the functions, initializers, subscripts and enum
    /// cases code inlined into other modules can use; and those default arguments.
    private static func inlinedCode(
        _ facts: FileFacts, symbol: (Int) -> SymbolID?, _ codebase: Codebase
    ) -> (code: [Int: [Range<Position>]], defaultArguments: [Range<Position>]) {
        let declarations = facts.declarations
        var code: [Int: [Range<Position>]] = [:]
        var defaultArguments: [Range<Position>] = []
        for (index, declaration) in declarations.enumerated() {
            var inlined: [Range<Position>] = []
            if declaration.attributes.contains(where: \.inlinesBody) {
                inlined += declaration.implementation
            }
            if declaration.kind == .variable, let parent = declaration.parent,
                declarations[parent].attributes.contains(where: { $0.name == "frozen" })
            {
                inlined += declaration.implementation + [declaration.untypedInitialValue].compactMap(\.self)
            }
            let defaults = declaration.parameters.compactMap(\.defaultValue)
            if !defaults.isEmpty, let symbol = symbol(index), isUsableByInlinedCode(symbol, codebase) {
                inlined += defaults
                defaultArguments += defaults
            }
            if !inlined.isEmpty {
                code[index] = inlined
            }
        }
        return (code, defaultArguments)
    }

    /// What the file declares that the compiler requires its type's modules imported for where the store records no
    /// type, and where: a property of a struct declared in code, which the store records nothing of, and a local
    /// variable or a closure in `inlinedCode`. A variable with neither an initial value nor accessors writes its type
    /// in full, and a static property's type needs no import.
    private static func unrecordedTypes(
        _ facts: FileFacts, _ inlinedCode: [Range<Position>], _ inlinedDefaultArguments: [Range<Position>]
    ) -> [(subject: String, position: Position)] {
        let declarations = facts.declarations
        func isInlined(_ position: Position) -> Bool {
            inlinedCode.contains { $0.contains(position) }
        }
        // A closure that is a default argument's whole value has the parameter's type, which the code writes.
        let closures = facts.closures.filter { isInlined($0.lowerBound) && !inlinedDefaultArguments.contains($0) }
        let variables = declarations.compactMap { declaration -> (subject: String, position: Position)? in
            guard declaration.kind == .variable, !declaration.modifiers.contains(where: { $0.name == "static" }),
                declaration.untypedInitialValue != nil || !declaration.implementation.isEmpty
            else {
                return nil
            }
            if let parent = declaration.parent, declarations[parent].kind == .struct, declarations[parent].isLocal {
                return ("property '\(declaration.name)' of a local struct", declaration.namePosition)
            }
            guard declaration.isLocal, isInlined(declaration.namePosition) else {
                return nil
            }
            return ("local variable '\(declaration.name)' in code inlined into other modules", declaration.namePosition)
        }
        return closures.map { ("closure in code inlined into other modules", $0.lowerBound) } + variables
    }
}

/// The types a checked interface or inlined code can give a value of, whose conformances it can use, as far as the
/// store and the source show them.
///
/// Code gives a value of a type only through what it writes: a declaration the store records a reference to, which its
/// USR spells the type of; a literal, of its default type or of one its context names; a type written in sugar or an
/// expression of one, as `[x]` or `a?.b`; and, in inlined code, the parameters, the result and the `self` of the
/// declaration it belongs to. Inferring a generic argument from these gives no other type, but for a type witness of a
/// conformance of one, as `S.Element` is.
private struct Producible {
    var types: Set<NominalType> = []
    /// The classes among them, whose superclasses' conformances are theirs.
    var classes: Set<NominalType> = []
    /// Whether it can hold a type the scan cannot name.
    var hasUnnamedType = false
    /// Whether it can hold a type no first-party record defines that nothing above names: an object literal's, a key
    /// path's, a regex literal's, a built-in expression macro's, a declaration's of another language, or what a
    /// typealias of another module names.
    var hasExternalType = false
    /// Whether it can hold any type: a type witness of a conformance, which an associated type projects from a
    /// concrete type and the store records nothing of, or what a declaration the scan cannot read, or a macro's
    /// expansion, gives.
    var hasAnyType = false

    mutating func formUnion(_ other: Producible) {
        types.formUnion(other.types)
        classes.formUnion(other.classes)
        hasUnnamedType = hasUnnamedType || other.hasUnnamedType
        hasExternalType = hasExternalType || other.hasExternalType
        hasAnyType = hasAnyType || other.hasAnyType
    }
}

/// Reads what the declarations and code of the first-party files can give a value of.
private struct Reading {
    let codebase: Codebase
    /// The generic types the first-party files declare whose requirements constrain an associated type of a generic
    /// parameter: an argument of one uses the conformances of a type witness of its own conformance.
    private var projecting: Set<NominalType> = []
    /// For each file, the literals, the implied types and the members named where the store records nothing, each
    /// sorted by position.
    private let files: [FileCode]
    /// For each first-party file, the declarations the compiler finds for a literal at each position.
    private let literalTypes: [[Position: [SymbolID]]]
    /// The modules the scan reads first-party files of.
    private let readModules: Set<ModuleID>
    /// For each symbol, `nominalType(of:)`, once read.
    private var nominalTypes: [NominalType??]
    /// For each symbol, `declarationType(of:)`, once read.
    private var declarationTypes: [DeclarationType??]
    private var symbolTypes: [SymbolID: Producible] = [:]

    init(_ codebase: Codebase) {
        self.codebase = codebase
        let model = codebase.model
        nominalTypes = Array(repeating: nil, count: model.symbols.count)
        declarationTypes = Array(repeating: nil, count: model.symbols.count)
        files = codebase.files.indices.map { FileCode(file: $0, codebase) }
        var literalTypes = [[Position: [SymbolID]]](repeating: [:], count: codebase.files.count)
        for reference in codebase.compilerLookups {
            if let file = model.records[reference.location.record].file {
                literalTypes[file][reference.location.position, default: []].append(reference.target)
            }
        }
        self.literalTypes = literalTypes
        readModules = Set(model.records.filter { $0.file != nil }.flatMap(\.modules))
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && [.struct, .class, .enum].contains(symbol.info.kind) {
            let constrainsAssociatedType = codebase.writtenDefinitions(of: id).contains { definition, declaration in
                codebase.writtenTypes.references(in: declaration.interface, of: definition.file).contains {
                    $0.targets.contains { model.symbols[$0].info.subkind == .swiftAssociatedType }
                }
            }
            if constrainsAssociatedType, let nominal = nominalType(of: id) {
                projecting.insert(nominal)
            }
        }
    }

    /// The type `symbol`, a struct, class, enum, protocol or typealias, is as a USR spells it; `nil` where the scan
    /// cannot name it.
    mutating func nominalType(of symbol: SymbolID) -> NominalType? {
        if let known = nominalTypes[symbol] {
            return known
        }
        let info = codebase.model.symbols[symbol].info
        let nominal = DeclarationTypes.nominalType(usr: info.usr, name: info.name)
        nominalTypes[symbol] = nominal
        return nominal
    }

    /// What the USR of `symbol`, a variable, function, initializer, subscript or enum case, spells.
    mutating func declarationType(of symbol: SymbolID) -> DeclarationType? {
        if let known = declarationTypes[symbol] {
            return known
        }
        let read = DeclarationTypes.declarationType(codebase.model.symbols[symbol].info.usr)
        declarationTypes[symbol] = read
        return read
    }

    /// What the interface of `symbol`, written as `declaration` in `file`, can use the conformances of: the types its
    /// USR spells, those the attributes written on it can give, as a property wrapper's type's arguments; or, where its
    /// USR spells none, those its written interface can give, but the protocols, superclass and raw type it inherits,
    /// which use no conformance of theirs.
    mutating func interface(of symbol: SymbolID, _ declaration: Declaration, in file: FileID) -> Producible {
        guard let read = declarationType(of: symbol) else {
            return code(in: declaration.interface, of: file, but: declaration.namesUsingNoConformance)
        }
        var interface =
            declaration.attributes.isEmpty
            ? Producible()
            : code(in: declaration.attributes.map(\.range), of: file, but: declaration.namesUsingNoConformance)
        interface.add(read, context: false, projecting: projecting, takesWitnesses: false)
        return interface
    }

    /// What the declaration `symbol`'s own type can be: a type itself, the type a typealias or an associated type's
    /// default names, or the type of a variable, function, initializer, subscript or enum case.
    mutating func type(of symbol: SymbolID) -> Producible {
        if let known = symbolTypes[symbol] {
            return known
        }
        // A typealias that names itself, through others, names no type.
        symbolTypes[symbol] = Producible()
        let model = codebase.model
        var type = Producible()
        switch model.symbols[symbol].info.kind {
        case .struct, .class, .enum, .protocol, .union:
            add(type: symbol, to: &type)
        case .typealias where !model.symbols[symbol].isDefined:
            let info = model.symbols[symbol].info
            if model.symbols[symbol].definingModules.contains(where: readModules.contains)
                || DeclarationTypes.isTypeMember(info.usr)
            {
                // A typealias of a file the scan does not read of a module it reads, or a type's, as a type witness
                // the compiler inferred is, which no record defines.
                type.hasAnyType = true
            } else {
                type.hasExternalType = true
            }
        case .typealias:
            for (definition, declaration) in codebase.writtenDefinitions(of: symbol) {
                guard let range = declaration.typeRange else {
                    continue
                }
                type.formUnion(code(in: [range], of: definition.file))
                if declaration.typeNames.contains("Self"), let parent = model.symbols[symbol].parent {
                    let owner = model.symbols[parent].extendedType ?? parent
                    if [.struct, .enum, .class].contains(model.symbols[owner].info.kind) {
                        add(type: owner, to: &type)
                    }
                }
            }
        default:
            if let read = declarationType(of: symbol) {
                type.add(read, context: false, projecting: projecting, takesWitnesses: false)
            } else {
                for (definition, declaration) in codebase.writtenDefinitions(of: symbol) {
                    type.formUnion(code(in: declaration.interface, of: definition.file))
                    type.hasAnyType = type.hasAnyType || declaration.untypedInitialValue != nil
                }
                type.hasAnyType = type.hasAnyType || codebase.declarations[symbol].isEmpty
            }
        }
        symbolTypes[symbol] = type
        return type
    }

    /// What `ranges` of `file`, code the compiler inlines into other modules, can give a value of, with what the
    /// declaration `symbol` it belongs to gives it: its parameters, its result and what it is declared in, as `self`.
    mutating func inlinedCode(_ ranges: [Range<Position>], of file: FileID, in symbol: SymbolID) -> Producible {
        let symbols = codebase.model.symbols
        let declaration = symbols[symbol].isAccessor ? symbols[symbol].parent ?? symbol : symbol
        var code = code(in: ranges, of: file)
        if let read = declarationType(of: declaration) {
            code.add(read, context: true, projecting: projecting, takesWitnesses: false)
        } else {
            code.formUnion(type(of: declaration))
            if let owner = codebase.model.enclosingType(of: declaration) {
                add(type: owner, to: &code)
            }
        }
        return code
    }

    /// What `ranges` of `file` write can give a value of: what each declaration the store records a reference to there
    /// gives, but at `skipped`; each literal's default type, and the types the compiler finds for one; each implied
    /// type; and, where it names a member the store records nothing at, a type witness of a conformance, which can be
    /// any type.
    mutating func code(
        in ranges: [Range<Position>], of file: FileID, but skipped: Set<Position> = []
    ) -> Producible {
        var code = Producible()
        for (position, targets) in codebase.writtenTypes.references(in: ranges, of: file)
        where !skipped.contains(position) {
            for target in targets {
                add(referenced: target, to: &code)
            }
        }
        let written = files[file]
        for literal in written.literals(in: ranges) {
            for alias in literalTypes[file][literal.position, default: []] {
                code.formUnion(type(of: alias))
            }
            if let type = Self.defaultLiteralTypes[literal.kind] {
                code.types.insert(type)
            } else {
                code.hasExternalType = true
            }
        }
        for implied in written.impliedTypes(in: ranges) {
            switch implied.kind {
            case .array: code.types.insert(NominalType(name: "Sa", modules: ["Swift"]))
            case .dictionary: code.types.insert(NominalType(name: "SD", modules: ["Swift"]))
            case .optional: code.types.insert(NominalType(name: "Sq", modules: ["Swift"]))
            case .standard: code.hasExternalType = true
            case .macroExpansion: code.hasAnyType = true
            }
        }
        if written.namesUnrecordedMember(in: ranges) {
            code.hasAnyType = true
        }
        return code
    }

    /// The default type of a literal of each kind but an object's, as the standard library's `IntegerLiteralType` and
    /// its siblings name it.
    private static let defaultLiteralTypes: [Literal.Kind: NominalType] = [
        .integer: NominalType(name: "Si", modules: ["Swift"]),
        .float: NominalType(name: "Sd", modules: ["Swift"]),
        .boolean: NominalType(name: "Sb", modules: ["Swift"]),
        .character: NominalType(name: "SS", modules: ["Swift"]),
        .string: NominalType(name: "SS", modules: ["Swift"]),
    ]

    /// Adds what a reference to `target` gives: a type itself; what a typealias names; a member of a generic parameter,
    /// as an associated type is, gives nothing concrete; and a variable, function, initializer, subscript or enum case
    /// its type and what it is declared in, or, where its USR spells none, a Clang declaration a type of another
    /// language and any other what its written interface gives.
    private mutating func add(referenced target: SymbolID, to code: inout Producible) {
        let symbol = codebase.model.symbols[target]
        switch symbol.info.kind {
        case .module, .parameter, .macro:
            return
        case .struct, .class, .enum, .protocol, .union:
            add(type: target, to: &code)
        case .typealias:
            if ![.swiftGenericTypeParam, .swiftAssociatedType].contains(symbol.info.subkind) {
                code.formUnion(type(of: target))
            }
        default:
            // A property's accessor, which the store records with the property.
            if Self.accessorSubkinds.contains(symbol.info.subkind) {
                return
            }
            if let read = declarationType(of: target) {
                code.add(read, context: true, projecting: projecting, takesWitnesses: true)
            } else if symbol.info.usr.hasPrefix("c:"), !symbol.isDefined {
                code.hasExternalType = true
            } else {
                code.formUnion(type(of: target))
            }
        }
    }

    private static let accessorSubkinds: Set<SymbolSubkind> = [
        .accessorGetter, .accessorSetter, .swiftAccessorWillSet, .swiftAccessorDidSet, .swiftAccessorAddressor,
        .swiftAccessorMutableAddressor, .swiftAccessorRead, .swiftAccessorModify, .swiftAccessorInit,
        .swiftAccessorBorrow, .swiftAccessorMutate,
    ]

    private mutating func add(type symbol: SymbolID, to code: inout Producible) {
        guard let nominal = nominalType(of: symbol) else {
            code.hasUnnamedType = true
            return
        }
        code.types.insert(nominal)
        if codebase.model.symbols[symbol].info.kind == .class {
            code.classes.insert(nominal)
        }
        if projecting.contains(nominal) {
            code.hasAnyType = true
        }
    }
}

extension Producible {
    /// Adds what a declaration's USR spells: its type's types and those of its conformances, and with `context` what it
    /// is declared in. A generic type of `projecting` that it names, or with `takesWitnesses` a member of a generic
    /// parameter, can give a type witness of a conformance its arguments are met with, which can be any type.
    fileprivate mutating func add(
        _ read: DeclarationType, context: Bool, projecting: Set<NominalType>, takesWitnesses: Bool
    ) {
        types.formUnion(read.types)
        types.formUnion(read.conformingTypes)
        if context {
            types.formUnion(read.context)
        }
        classes.formUnion(read.classes)
        hasAnyType =
            hasAnyType || (takesWitnesses && read.namesAssociatedType) || !projecting.isDisjoint(with: read.types)
    }
}

/// What a first-party file writes of literals, implied types and members named where the store records nothing, for
/// what a range of it holds.
private struct FileCode {
    private let literals: [Literal]
    private let impliedTypes: [ImpliedType]
    /// Where the file names a member that is not a tuple's element where the store records nothing: one the compiler
    /// synthesizes, or a type witness it infers.
    private let unrecordedMembers: [Position]

    init(file: FileID, _ codebase: Codebase) {
        let facts = codebase.files[file]
        literals = facts.literals.sorted { $0.position < $1.position }
        impliedTypes = facts.impliedTypes.sorted { $0.position < $1.position }
        let types = codebase.writtenTypes
        unrecordedMembers = facts.memberNames.filter { member in
            !types.isRecorded(member.position, in: file) && types.declarers(of: member, in: file) != .declarers([])
        }.map(\.position).sorted()
    }

    func literals(in ranges: [Range<Position>]) -> [Literal] {
        ranges.flatMap { Self.elements(of: literals, at: \.position, in: $0) }
    }

    func impliedTypes(in ranges: [Range<Position>]) -> [ImpliedType] {
        ranges.flatMap { Self.elements(of: impliedTypes, at: \.position, in: $0) }
    }

    func namesUnrecordedMember(in ranges: [Range<Position>]) -> Bool {
        ranges.contains { !Self.elements(of: unrecordedMembers, at: \.self, in: $0).isEmpty }
    }

    /// The elements of `sorted`, ordered by `position`, at a position in `range`.
    private static func elements<Element>(
        of sorted: [Element], at position: (Element) -> Position, in range: Range<Position>
    ) -> ArraySlice<Element> {
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = (low + high) / 2
            if position(sorted[middle]) < range.lowerBound {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return sorted[low...].prefix { position($0) < range.upperBound }
    }
}

/// The conformances extensions declare, by the modules that declare each.
private struct ExtensionConformances {
    /// For each type an extension declares a conformance of, for each such extension, the modules one of which
    /// declares it.
    private let byType: [NominalType: Set<Set<ModuleID>>]
    /// Those of every type.
    private let all: Set<Set<ModuleID>>
    /// Those of the types the scan cannot name.
    private let ofUnnamedTypes: Set<Set<ModuleID>>
    /// Those of the types no first-party record defines.
    private let ofExternalTypes: Set<Set<ModuleID>>
    /// Those of the classes no first-party record defines, one of which can be the superclass of a class whose
    /// superclasses the store does not show.
    private let ofExternalClasses: Set<Set<ModuleID>>
    /// For each class a record the store holds defines, as a package's or a first-party one does, its superclass;
    /// `nil` for one the scan cannot name. The store shows no superclass of a system module's class.
    private let superclasses: [NominalType: [NominalType?]]

    init(_ codebase: Codebase, _ reading: inout Reading) {
        let symbols = codebase.model.symbols
        var byType: [NominalType: Set<Set<ModuleID>>] = [:]
        var ofUnnamedTypes = Set<Set<ModuleID>>()
        var ofExternalTypes = Set<Set<ModuleID>>()
        var ofExternalClasses = Set<Set<ModuleID>>()
        for (type, extensions) in codebase.writtenTypes.conformingExtensions {
            let modules = Set(extensions.map { Set(symbols[$0].definingModules) })
            if let nominal = reading.nominalType(of: type) {
                byType[nominal, default: []].formUnion(modules)
            } else {
                ofUnnamedTypes.formUnion(modules)
            }
            if !symbols[type].isDefined {
                ofExternalTypes.formUnion(modules)
                if symbols[type].info.kind == .class {
                    ofExternalClasses.formUnion(modules)
                }
            }
        }
        var superclasses: [NominalType: [NominalType?]] = [:]
        for (id, symbol) in symbols.enumerated() where !symbol.definingModules.isEmpty && symbol.info.kind == .class {
            if let nominal = reading.nominalType(of: id) {
                superclasses[nominal, default: []] += symbol.supertypes.filter { symbols[$0].info.kind == .class }.map {
                    reading.nominalType(of: $0)
                }
            }
        }
        self.byType = byType
        all = Set(byType.values.joined()).union(ofUnnamedTypes)
        self.ofUnnamedTypes = ofUnnamedTypes
        self.ofExternalTypes = ofExternalTypes
        self.ofExternalClasses = ofExternalClasses
        self.superclasses = superclasses
    }

    /// Those `producible` can use: those of each of its types, and of each superclass of each of its classes; those of
    /// every class no first-party record defines for a class whose superclasses the store does not show, which are
    /// such classes; and those of every type of a kind it can hold that `Producible` cannot name.
    func used(by producible: Producible) -> Set<Set<ModuleID>> {
        if producible.hasAnyType {
            return all
        }
        var used = producible.types.reduce(into: Set<Set<ModuleID>>()) { $0.formUnion(byType[$1, default: []]) }
        var seen: Set<NominalType> = []
        var pending = Array(producible.classes)
        while let type = pending.popLast() {
            guard seen.insert(type).inserted else {
                continue
            }
            guard let supertypes = superclasses[type] else {
                used.formUnion(ofExternalClasses)
                continue
            }
            for superclass in supertypes {
                if let superclass {
                    used.formUnion(byType[superclass, default: []])
                    pending.append(superclass)
                } else {
                    used.formUnion(ofUnnamedTypes)
                }
            }
        }
        // A mangled name names a Clang type by its C name, which the USR of an extension of it can spell otherwise.
        if producible.hasUnnamedType || producible.types.contains(where: { $0.modules.isSubset(of: ["__C"]) }) {
            used.formUnion(ofUnnamedTypes)
        }
        if producible.hasExternalType {
            used.formUnion(ofExternalTypes)
        }
        return used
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

    /// Where it names a protocol, superclass or raw type it inherits, or what an attribute written on it names, as a
    /// property wrapper, a global actor or a macro: none uses a conformance of what it names, though the generic
    /// arguments and the arguments written with it can.
    fileprivate var namesUsingNoConformance: Set<Position> {
        Set(inheritance.map(\.position) + attributes.map(\.position))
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
