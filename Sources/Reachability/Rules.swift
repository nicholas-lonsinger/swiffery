import Foundation
import IndexStoreReader
import ResourceReferences
import SourceFacts

/// The rules that decide what keeps a first-party declaration alive, each stated over what the store records and what
/// the source writes.
///
/// A rule either adds to the retention graph or names roots.
enum Rules {
    /// A declaration a root keeps alive, and where the code that makes it a root is written: the declaration itself,
    /// or a reference to it.
    struct Root {
        let symbol: SymbolID
        let location: StoreModel.Location
    }

    /// A reference keeps its target alive while the declaration it is written in is alive, and in a build without
    /// `DEBUG` only if that build compiles the reference; so does a type or an extension keep the supertypes and
    /// protocols it declares, and an extension its type.
    static func references(_ codebase: Codebase, into graph: inout RetentionGraph) {
        for use in codebase.uses {
            graph.keep(use.target, aliveWith: use.user, ships: codebase.ships(at: use.location), for: .compiling)
        }
    }

    /// A member keeps alive the declaration it belongs to; belonging to a type does not by itself keep a member alive.
    ///
    /// An extension is alive while a member of it is, or while a conformance it declares is used: as for a witness,
    /// while both its type and the protocol are alive. Only then do the references it writes itself, in its
    /// constraints and its inheritance clause, keep anything alive.
    static func membership(_ model: StoreModel, into graph: inout RetentionGraph) {
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            if let parent = symbol.parent {
                graph.keep(parent, aliveWith: id, for: .compiling)
            }
            if let type = symbol.extendedType {
                for conformance in symbol.supertypes {
                    graph.keep(id, aliveWithBoth: type, and: conformance, for: .compiling)
                }
            }
        }
    }

    /// An override or a witness is alive while both its type and the declaration it overrides or witnesses are, so
    /// that a used requirement keeps alive only the witnesses of used conformers. A base outside the analyzed code is
    /// always alive, so a member overriding or witnessing one lives with its type.
    ///
    /// Each base gives a rule of its own. A member that overrides a class's method, property or subscript can go,
    /// leaving the base's to be inherited, and every use the compiler resolves to the override — a call, `super`, a
    /// covariant result — is a reference the store records. Any other base is needed to compile: a conformance does not
    /// compile without its witness, and a subclass that overrides an initializer inherits its superclass's convenience
    /// initializers only while it overrides each designated one.
    ///
    /// A member written `override` does not compile without the member it overrides, nor does one a macro's expansion
    /// writes, which overrides a class's member only where written `override`, and an initializer the compiler writes
    /// for a subclass to inherit one does not exist without it: each keeps alive each base in a type of its own type's
    /// kind, a class's member for a class's, a protocol's for a protocol's, and not a requirement it witnesses. An
    /// initializer written `required` alone compiles without the one it overrides.
    static func overridesAndWitnesses(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        func typeKind(_ symbol: SymbolID) -> SymbolKind? {
            model.enclosingType(of: symbol).map { model.symbols[$0].info.kind }
        }
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            let type = model.enclosingType(of: id)
            let isInitializer = symbol.info.kind == .constructor
            let needsBases =
                symbol.isImplicit
                || codebase.declarations[id].contains { declaration in
                    declaration.modifiers.contains { $0.name == "override" }
                }
            for base in symbol.bases {
                let purpose: RetentionGraph.Purpose =
                    !isInitializer && isClassMember(base, model) ? .running : .compiling
                if let type {
                    graph.keep(id, aliveWithBoth: type, and: base, for: purpose)
                } else {
                    graph.keep(id, aliveWith: base, for: purpose)
                }
                if needsBases, let kind = typeKind(id), typeKind(base) == kind {
                    graph.keep(base, aliveWith: id, for: .compiling)
                }
            }
        }
    }

    /// A conformance that names no witness of an associated type of its protocol may have the compiler infer one from
    /// the witness of any requirement that names an associated type of the protocol, directly or through a typealias:
    /// the one inferred, or another whose constraint fixes it. While the associated type and the conforming type are
    /// alive, each such witness and its requirement are needed to compile the conformance.
    ///
    /// The store records the witness of an associated type a conformance names — a typealias or a nested type of the
    /// type, of an extension of it, of a superclass, or of a protocol extension — and none of one the compiler infers.
    /// The code that records a witnessing makes both rules, so each is written in its kept declaration's clause or in a
    /// keeper's: the witness's own definition, or the conformer's apart from it.
    static func inferringWitnesses(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        let associatedTypes = model.associatedTypes()
        var typeNames: [SymbolID: [SymbolID]] = [:]
        for use in codebase.uses where model.symbols[use.target].info.kind == .typealias {
            typeNames[use.user, default: []].append(use.target)
        }
        func namesAssociatedType(_ requirement: SymbolID, of owner: SymbolID) -> Bool {
            var pending = [requirement]
            var visited: Set<SymbolID> = [requirement]
            while let user = pending.popLast() {
                for name in typeNames[user, default: []] where visited.insert(name).inserted {
                    if model.symbols[name].info.subkind != .swiftAssociatedType {
                        pending.append(name)
                    } else if model.symbols[name].parent == owner {
                        return true
                    }
                }
            }
            return false
        }

        var explicit: Set<TypeWitness> = []
        for witness in model.witnesses where model.symbols[witness.base].info.subkind == .swiftAssociatedType {
            if let type = model.conformingType(of: witness) {
                explicit.insert(TypeWitness(type: type, associatedType: witness.base))
            }
        }
        var seen: Set<StoreModel.Witness> = []
        for witness in model.witnesses where seen.insert(witness).inserted {
            let requirement = witness.base
            guard let owner = model.symbols[requirement].parent, let inferable = associatedTypes[owner],
                let type = model.conformingType(of: witness), namesAssociatedType(requirement, of: owner)
            else {
                continue
            }
            for associatedType in inferable
            where !explicit.contains(TypeWitness(type: type, associatedType: associatedType)) {
                if model.symbols[witness.witness].isDefined {
                    graph.keep(
                        witness.witness, aliveWithBoth: associatedType, and: witness.conformer ?? type, for: .compiling)
                }
                graph.keep(
                    requirement, aliveWithBoth: associatedType, and: witness.conformer ?? witness.witness,
                    for: .compiling)
            }
        }
    }

    /// The witness a conforming type names for an associated type.
    private struct TypeWitness: Hashable {
        let type: SymbolID
        let associatedType: SymbolID
    }

    /// Whether `base` is a member of a class rather than a requirement of a protocol: a first-party one by the type it
    /// is written in, one of another module by an Objective-C class's USR. A Swift declaration of another module is
    /// not told apart, and counts as a requirement.
    private static func isClassMember(_ base: SymbolID, _ model: StoreModel) -> Bool {
        guard model.symbols[base].isDefined else {
            return model.symbols[base].info.usr.hasPrefix("c:objc(cs)")
        }
        return model.enclosingType(of: base).map { model.symbols[$0].info.kind == .class } ?? false
    }

    /// A class's initializer runs one of its superclass's. One written in the class that calls neither `super.init` nor
    /// `self.init` runs the superclass's `init()` through the `super.init()` the compiler inserts, which the store does
    /// not record; one the compiler synthesizes to inherit an initializer runs the one it overrides, which
    /// `overridesAndWitnesses` keeps.
    ///
    /// A class declared in a body holds no symbol, and neither do its initializers, so the store records no call of
    /// one: the declaration around it, which the reference to its superclass is attributed to, keeps alive every
    /// initializer of the superclass when the local class writes no designated initializer and so inherits them, and
    /// the superclass's `init()` when one it writes does not delegate.
    static func superclassInitializers(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        var initializers: [SymbolID: [SymbolID]] = [:]
        var argumentlessInitializers: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .constructor {
            if let type = model.enclosingType(of: id) {
                initializers[type, default: []].append(id)
            }
            if symbol.info.name == "init()", let type = symbol.parent {
                argumentlessInitializers[type, default: []].append(id)
            }
        }
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .constructor {
            guard let type = model.enclosingType(of: id), let superclass = model.superclass(of: type),
                codebase.declarations[id].contains(where: { !$0.delegates })
            else {
                continue
            }
            for initializer in argumentlessInitializers[superclass, default: []] {
                graph.keep(initializer, aliveWith: id, for: .compiling)
            }
        }

        for subclass in codebase.localSubclasses {
            let designated = subclass.members.filter { member in
                member.kind == .initializer && !member.modifiers.contains { $0.name == "convenience" }
            }
            let run =
                designated.isEmpty
                ? initializers[subclass.superclass, default: []]
                : designated.contains { !$0.delegates }
                    ? argumentlessInitializers[subclass.superclass, default: []] : []
            for initializer in run {
                graph.keep(initializer, aliveWith: subclass.user, for: .compiling)
            }
        }
    }

    /// An enumeration that conforms to `CaseIterable` keeps its cases alive: the `allCases` the compiler synthesizes
    /// names each one, of the cases there are, so deleting one leaves the enumeration compiling.
    static func caseIterableCases(_ model: StoreModel, into graph: inout RetentionGraph) {
        let conformances = Conformances(model)
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .enumConstant {
            if let type = symbol.parent, conformances.contains(type, "s:s12CaseIterableP") {
                graph.keep(id, aliveWith: type, for: .running)
            }
        }
    }

    /// An enumeration with a raw type keeps its cases alive: the `init(rawValue:)` the compiler synthesizes makes each
    /// one. Its cases are needed to compile it, too: an enumeration with a raw type and no case does not compile, nor
    /// does one where deleting a case gives the next an implicit raw value another case has (`swiftc` 6.4.2).
    ///
    /// The store records a raw type as a `baseOf` of the enumeration, as it records each protocol the enumeration
    /// declares; an enumeration has no superclass, so a supertype that is not a protocol is its raw type.
    static func rawValueCases(_ model: StoreModel, into graph: inout RetentionGraph) {
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .enumConstant {
            if let type = symbol.parent,
                model.symbols[type].supertypes.contains(where: { model.symbols[$0].info.kind != .protocol })
            {
                graph.keep(id, aliveWith: type, for: .compiling)
            }
        }
    }

    /// A type that conforms to `Encodable` or `Decodable` and leaves that direction to the compiler keeps alive what
    /// the synthesized members name: its stored instance properties, or an enumeration's cases, and its `CodingKeys`,
    /// with the cases of that enumeration or of the `CodingKey` enumeration a `CodingKeys` typealias names. A type that
    /// defines `encode(to:)` synthesizes no encoding, and one that defines `init(from:)` no decoding.
    static func synthesizedCoding(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        let conformances = Conformances(model)
        let encode = model.symbol(withUSR: "s:SE6encode2toys7Encoder_p_tKF")
        let decode = model.symbol(withUSR: "s:Se4fromxs7Decoder_p_tKcfc")
        var encodes: Set<SymbolID> = []
        var decodes: Set<SymbolID> = []
        var computedProperties: Set<SymbolID> = []
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && !symbol.isImplicit {
            if let type = model.enclosingType(of: id) {
                if let encode, symbol.bases.contains(encode) {
                    encodes.insert(type)
                }
                if let decode, symbol.bases.contains(decode) {
                    decodes.insert(type)
                }
            }
            if symbol.isAccessor, symbol.info.subkind == .accessorGetter, let property = symbol.parent {
                computedProperties.insert(property)
            }
        }
        func synthesizesCoding(_ type: SymbolID) -> Bool {
            (!encodes.contains(type) && conformances.contains(type, "s:SE"))
                || (!decodes.contains(type) && conformances.contains(type, "s:Se"))
        }
        func isCodingKeys(_ symbol: StoreModel.Symbol) -> Bool {
            [.enum, .typealias].contains(symbol.info.kind) && symbol.info.name == "CodingKeys"
        }
        // The key enumerations synthesis reads, each with the `CodingKeys` that names it.
        var keys: [SymbolID: SymbolID] = [:]
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && symbol.info.kind == .enum && isCodingKeys(symbol) {
            keys[id] = id
        }
        for use in codebase.uses
        where model.symbols[use.user].info.kind == .typealias && isCodingKeys(model.symbols[use.user])
            && model.symbols[use.target].info.kind == .enum && conformances.contains(use.target, "s:s9CodingKeyP")
        {
            keys[use.target] = use.user
        }

        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            guard let owner = symbol.parent else {
                continue
            }
            let isNamedBySynthesis =
                switch symbol.info.kind {
                case .instanceProperty: symbol.info.subkind != .swiftSubscript && !computedProperties.contains(id)
                case .enumConstant: true
                default: isCodingKeys(symbol)
                }
            if isNamedBySynthesis, synthesizesCoding(owner) {
                graph.keep(id, aliveWith: owner, for: .compiling)
            } else if symbol.info.kind == .enumConstant, let codingKeys = keys[owner],
                let type = model.symbols[codingKeys].parent, synthesizesCoding(type)
            {
                graph.keep(id, aliveWith: codingKeys, for: .compiling)
            }
        }
    }

    /// A deinitializer lives with its class, and an accessor with its property or subscript.
    static func deinitializersAndAccessors(_ model: StoreModel, into graph: inout RetentionGraph) {
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            if symbol.isAccessor, let owner = symbol.parent {
                graph.keep(id, aliveWith: owner, for: .compiling)
            } else if symbol.info.kind == .destructor, let type = model.enclosingType(of: id) {
                graph.keep(id, aliveWith: type, for: .compiling)
            }
        }
    }

    /// The attributes that expose a member to Objective-C.
    private static let objcAttributes: Set<String> = [
        "objc", "IBAction", "IBOutlet", "IBInspectable", "IBSegueAction", "NSManaged", "GKInspectable",
    ]

    /// Whether Objective-C can name `symbol` by string — a selector, key-value coding, Interface Builder, a scripting
    /// definition — where the store records no reference. The store gives a `c:` USR to a non-generic class that
    /// inherits from `NSObject` and to each member the compiler exposes in one; in any other class, an attribute marks
    /// it: one that exposes it, or for a method, property or initializer, `@objc` on its extension or `@objcMembers`
    /// on its class or a superclass, which this takes to expose it whether or not it is `@nonobjc` or Objective-C can
    /// represent its type.
    static func isExposedToObjectiveC(_ symbol: SymbolID, _ codebase: Codebase) -> Bool {
        let model = codebase.model
        func carries(_ id: SymbolID, _ attributes: Set<String>) -> Bool {
            codebase.declarations[id].contains { $0.attributes.contains { attributes.contains($0.name) } }
        }
        if model.symbols[symbol].info.usr.hasPrefix("c:") || carries(symbol, objcAttributes) {
            return true
        }
        guard objcMemberKinds.contains(model.symbols[symbol].info.kind), let parent = model.symbols[symbol].parent,
            let type = model.enclosingType(of: symbol), model.symbols[type].info.kind == .class,
            !model.symbols[type].info.usr.hasPrefix("c:")
        else {
            return false
        }
        return (model.symbols[parent].info.kind == .extension && carries(parent, ["objc"]))
            || sequence(first: type, next: model.superclass(of:)).contains { carries($0, ["objcMembers"]) }
    }

    /// The kinds of member that `@objcMembers`, or `@objc` on an extension, exposes.
    private static let objcMemberKinds: Set<SymbolKind> = [
        .instanceMethod, .classMethod, .staticMethod, .instanceProperty, .classProperty, .staticProperty, .constructor,
    ]

    /// A member visible to Objective-C lives with its type. The names the compiler checks, `#selector` and `#keyPath`,
    /// are references the store records.
    static func objcMembers(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            if isExposedToObjectiveC(id, codebase), let type = model.enclosingType(of: id) {
                graph.keep(id, aliveWith: type, for: .running)
            }
        }
    }

    /// The members an attribute requires the type that carries it to have, one at least, or makes the compiler call on
    /// it by name where the store records none of the calls, each by its name as the store spells it, or by how that
    /// begins where the entry ends in `(`, under the attribute.
    ///
    /// The store records the compiler's calls of a result builder's methods, of a wrapper's `init(wrappedValue:)` and
    /// of `subscript(dynamicMember:)`, each as an implicit reference.
    private static let attributeMemberNames: [String: [String]] = [
        // A wrapped property's accessors read `wrappedValue`, which the wrapper must have, or the enclosing-instance
        // subscript in its stead, and its `$` name `projectedValue`, or the projected enclosing-instance subscript; a
        // wrapped parameter's `$` argument passes through `init(projectedValue:)`.
        "propertyWrapper": [
            "wrappedValue", "projectedValue", "subscript(_enclosingInstance:wrapped:storage:)",
            "subscript(_enclosingInstance:projected:storage:)", "init(projectedValue:)",
        ],
        // Calling a value of the type calls one of these, and the type must have one whether code calls it or not.
        "dynamicCallable": ["dynamicallyCall(withArguments:)", "dynamicallyCall(withKeywordArguments:)"],
        // The type must have one whether code reads a dynamic member or not.
        "dynamicMemberLookup": ["subscript(dynamicMember:)"],
        // The builder must have a `buildBlock` method, or both `buildPartialBlock` ones, whether code applies it or
        // not.
        "resultBuilder": ["buildBlock(", "buildPartialBlock("],
    ]

    /// For each symbol, the types whose attribute requires it as a member, or makes the compiler call it by name where
    /// the store records none of the calls: a member of the type, of an extension of it, of a superclass, or of a
    /// protocol it or a superclass conforms to, or an extension of one, which is where the compiler looks a member up.
    /// The store records none of the superclasses and protocols of a type outside the analyzed code, through which
    /// lookup goes on, so a member of an extension of such a type may be any attributed type's.
    static func attributeTypes(_ codebase: Codebase) -> [[SymbolID]] {
        let model = codebase.model
        let conformances = Conformances(model)
        // Each attributed type with the names it takes, and for each type or protocol whose members it takes, those.
        var attributed: [(type: SymbolID, names: [String])] = []
        var takers: [SymbolID: [(type: SymbolID, names: [String])]] = [:]
        for (type, declarations) in codebase.declarations.enumerated() {
            let names = declarations.flatMap(\.attributes).flatMap { attributeMemberNames[$0.name, default: []] }
            guard !names.isEmpty else {
                continue
            }
            attributed.append((type, names))
            for declaring in sequence(first: type, next: model.superclass(of:)) {
                for holder in [declaring] + conformances.protocols(of: declaring) {
                    takers[holder, default: []].append((type, names))
                }
            }
        }
        var types = [[SymbolID]](repeating: [], count: model.symbols.count)
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            guard let parent = symbol.parent,
                [.class, .struct, .enum, .protocol, .extension].contains(model.symbols[parent].info.kind),
                let holder = model.enclosingType(of: id)
            else {
                continue
            }
            let name = symbol.info.name
            let holderTakers = model.symbols[holder].isDefined ? takers[holder, default: []] : attributed
            for (type, names) in holderTakers where !types[id].contains(type) {
                if names.contains(where: { $0.hasSuffix("(") ? name.hasPrefix($0) : name == $0 }) {
                    types[id].append(type)
                }
            }
        }
        return types
    }

    /// A type keeps alive the members an attribute it carries requires it to have, or makes the compiler call on it by
    /// name where the store records none of the calls. Of the members an attribute requires, any one compiles the type,
    /// and a rule that keeps one only while no other is alive would not be monotone: each is kept.
    static func attributeMembers(_ codebase: Codebase, into graph: inout RetentionGraph) {
        for (member, types) in attributeTypes(codebase).enumerated() {
            for type in types {
                graph.keep(member, aliveWith: type, for: .compiling)
            }
        }
    }

    /// Whether `initializer` is `init()`, or each parameter one of its declarations writes has a default value: of a
    /// wrapper's own initializers, the one that gives a variable it wraps, written without an initial value or
    /// attribute arguments, its first value, which the compiler requires to be as accessible as the wrapper (`swiftc`
    /// 6.4.2).
    static func takesNoArgument(_ initializer: SymbolID, _ codebase: Codebase) -> Bool {
        codebase.model.symbols[initializer].info.name == "init()"
            || codebase.declarations[initializer].contains { declaration in
                declaration.parameters.allSatisfy { $0.arity == .oneOrNone }
            }
    }

    /// A stored variable written with no initial value takes its first value from an initializer of its type, which a
    /// class or an actor does not compile without; or from its wrapper's own initializer that takes no argument, where
    /// the wrapping attribute writes no arguments; or, a `var` whose type is written `T?` or `T!` and that nothing
    /// wraps, as `nil` (`swiftc` 6.4.2). Whether a wrapper gives one is its declaration's to say, which can be outside
    /// the analyzed code, and a macro attached to the type can wrap the variable, which the store records at the
    /// macro's attribute, outside the variable's declaration. The store records at a wrapping attribute an implicit
    /// call of the wrapper's `init(wrappedValue:)` where it has one, whichever initializer gives the value.
    ///
    /// Each compilation of such a variable keeps alive, while the variable is alive, each initializer that takes no
    /// argument of the wrapper whose initializer the store records a call of at an attribute that writes no arguments;
    /// and, for a class or an actor, unless the variable starts as `nil` with nothing the store records of it outside
    /// its declaration, one designated initializer of the type that compilation writes: the first, and the first that
    /// a build without `DEBUG` compiles, where it is another; none where one lives with the type, overriding or
    /// witnessing a declaration outside the analyzed code. Any designated initializer compiles the type, and the first
    /// written is the one a reader can tell.
    static func firstValues(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        // Each type's initializers written in it, not in an extension of it.
        var initializers: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .constructor {
            if let type = symbol.parent {
                initializers[type, default: []].append(id)
            }
        }
        var uses: [SymbolID: [StoreModel.Use]] = [:]
        for use in codebase.uses
        where codebase.declarations[use.user].contains(where: { $0.missingInitialValue != nil }) {
            uses[use.user, default: []].append(use)
        }
        func designatedInitializers(of type: SymbolID, in record: RecordID) -> [SymbolID] {
            let isActor = codebase.writtenDefinitions(of: type).contains { definition, declaration in
                definition.location.record == record && declaration.kind == .actor
            }
            var written: [(position: Position, initializer: SymbolID, ships: Bool, lives: Bool)] = []
            for initializer in initializers[type, default: []] {
                let lives = model.symbols[initializer].bases.contains { !model.symbols[$0].isDefined }
                for (definition, declaration) in codebase.writtenDefinitions(of: initializer)
                where definition.location.record == record && !(isActor && declaration.delegates)
                    && !declaration.modifiers.contains(where: { $0.name == "convenience" })
                {
                    written.append(
                        (definition.location.position, initializer, codebase.ships(at: definition.location), lives))
                }
            }
            written.sort { $0.position < $1.position }
            var kept: [SymbolID] = []
            for candidates in [written, written.filter(\.ships)] where !candidates.contains(where: \.lives) {
                if let first = candidates.first?.initializer, !kept.contains(first) {
                    kept.append(first)
                }
            }
            return kept
        }

        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            for (definition, declaration) in codebase.writtenDefinitions(of: id) {
                guard let missing = declaration.missingInitialValue else {
                    continue
                }
                let record = definition.location.record
                let recorded = uses[id, default: []].filter { $0.location.record == record }
                for attribute in declaration.attributes where attribute.arguments == nil {
                    for use in recorded
                    where use.location.position == attribute.position
                        && model.symbols[use.target].info.kind == .constructor
                    {
                        let wrapper = model.enclosingType(of: use.target)
                        for initializer in wrapper.flatMap({ initializers[$0] }) ?? []
                        where takesNoArgument(initializer, codebase) {
                            graph.keep(initializer, aliveWith: id, for: .compiling)
                        }
                    }
                }
                let startsAsNil =
                    missing == .startsAsNil && recorded.allSatisfy { declaration.range.contains($0.location.position) }
                guard !startsAsNil, symbol.info.kind == .instanceProperty, let type = symbol.parent,
                    model.symbols[type].info.kind == .class
                else {
                    continue
                }
                for initializer in designatedInitializers(of: type, in: record) {
                    graph.keep(initializer, aliveWith: id, for: .compiling)
                }
            }
        }
    }

    /// The modules whose frameworks find, at run time, the types that conform to their protocols.
    private static let discoveringModules: Set<String> = ["AppIntents"]

    /// A property carrying a property wrapper of a module in `discoveringModules` lives with its type: the framework
    /// that finds the type reads it.
    static func discoveredProperties(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        for use in codebase.uses
        where model.symbols[use.target].info.swiftModule.map(discoveringModules.contains) == true {
            let property = model.symbols[use.user]
            guard property.info.kind == .instanceProperty, let type = model.enclosingType(of: use.user),
                codebase.declarations[use.user].contains(where: { declaration in
                    declaration.attributes.contains { $0.position == use.location.position }
                })
            else {
                continue
            }
            graph.keep(use.user, aliveWith: type, for: .running)
        }
    }

    // MARK: Roots

    /// Code outside every declaration runs. Each reference written there is a root: in a file with top-level code,
    /// which runs when its program starts; in a freestanding macro's arguments at file scope, which its expansion
    /// holds; or in a file outside the analyzed code, all of which is alive. So is each top-level variable of a file
    /// with top-level code, whose initializer runs in order with that code.
    static func topLevelCode(_ codebase: Codebase) -> [Root] {
        var roots = codebase.unattributedReferences.map { Root(symbol: $0.target, location: $0.location) }
        for (id, symbol) in codebase.model.symbols.enumerated()
        where symbol.info.kind == .variable && symbol.parent == nil {
            for definition in symbol.definitions where codebase.files[definition.file].hasTopLevelCode {
                roots.append(Root(symbol: id, location: definition.location))
            }
        }
        return roots
    }

    /// The attributes that mark a type as its program's entry point.
    private static let entryPointAttributes: Set<String> = ["main", "NSApplicationMain", "UIApplicationMain"]

    /// A type marked as its program's entry point runs when the program starts: it, or the extension of it that
    /// carries the mark, is a root, and so is the static `main()` the compiler calls on the type.
    static func entryPointTypes(_ codebase: Codebase) -> [Root] {
        let model = codebase.model
        var mains: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && [.staticMethod, .classMethod].contains(symbol.info.kind)
            && symbol.info.name == "main()"
        {
            if let type = model.enclosingType(of: id) {
                mains[type, default: []].append(id)
            }
        }
        let conformances = Conformances(model)
        var roots: [Root] = []
        for (id, declarations) in codebase.declarations.enumerated()
        where declarations.contains(where: { $0.attributes.contains { entryPointAttributes.contains($0.name) } }) {
            let location = model.symbols[id].definitions[0].location
            roots.append(Root(symbol: id, location: location))
            let type = model.symbols[id].extendedType ?? id
            roots += calledMain(of: type, mains, model, conformances).map { Root(symbol: $0, location: location) }
        }
        return roots
    }

    /// The first-party `main()` declarations a call of `type.main()` resolves to, as the call the compiler writes for
    /// an entry point does: the type's own, else the nearest superclass's, else those an extension of each most refined
    /// protocol the type or a superclass conforms to provides.
    ///
    /// The ranking was established with `swiftc` 6.4.2: a superclass's `main()` wins over a protocol extension's, even
    /// one of a protocol the type itself conforms to; a protocol extension's wins over that of a protocol it refines,
    /// directly or not, whichever class declares the conformance; two from unrelated protocols do not compile. Only a
    /// constraint on an extension, which this does not read, tells two of one protocol apart, so both are kept.
    private static func calledMain(
        of type: SymbolID, _ mains: [SymbolID: [SymbolID]], _ model: StoreModel, _ conformances: Conformances
    ) -> [SymbolID] {
        let classes = Array(sequence(first: type, next: model.superclass(of:)))
        if let own = classes.lazy.compactMap({ mains[$0] }).first {
            return own
        }
        let candidates = Set(classes.flatMap(conformances.protocols(of:))).filter { mains[$0] != nil }
        return candidates.filter { candidate in
            !candidates.contains { $0 != candidate && conformances.protocols(of: $0).contains(candidate) }
        }.sorted().flatMap { mains[$0]! }
    }

    /// The modules that run as programs: each compiles a file with top-level code, or a declaration in `entryPoints`.
    static func programs(_ codebase: Codebase, entryPoints: [Root]) -> Set<ModuleID> {
        let model = codebase.model
        var programs = Set(entryPoints.flatMap { model.records[$0.location.record].modules })
        for record in model.records {
            if let file = record.file, codebase.files[file].hasTopLevelCode {
                programs.formUnion(record.modules)
            }
        }
        return programs
    }

    /// A class a resource file names is a root, as the system finds it by that name and instantiates it.
    ///
    /// The Objective-C runtime finds a Swift class by a bare name only when that is the class's runtime name, wherever
    /// it is declared: the name `@_objcRuntimeName(Name)` gives it, else the one `@objc(Name)` does. It finds one by
    /// `Module.Name` only when it is a top-level class with that Swift name in that module, whatever `@objc` name it
    /// has, and neither generic nor `private` or `fileprivate`, whose runtime names hold more (`NSClassFromString` and
    /// `Bundle.principalClass`, `swiftc` 6.4.2 on macOS 27). No file says which module `$(PRODUCT_MODULE_NAME)` is, so
    /// such a name matches the top-level classes of that name in every module.
    static func classesNamed(by resources: [ResourceFile], _ codebase: Codebase) -> [Root] {
        let model = codebase.model
        let generic = Set(
            model.symbols.filter { $0.isDefined && $0.info.subkind == .swiftGenericTypeParam }.compactMap(\.parent))
        var runtimeNamed: [String: [SymbolID]] = [:]
        var topLevel: [String: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .class {
            let declarations = codebase.declarations[id]
            let isFilePrivate = declarations.contains {
                $0.modifiers.contains { $0.name == "private" || $0.name == "fileprivate" }
            }
            if symbol.parent == nil, !generic.contains(id), !isFilePrivate {
                topLevel[symbol.info.name, default: []].append(id)
            }
            let attributes = declarations.flatMap(\.attributes)
            let runtimeName = ["_objcRuntimeName", "objc"].lazy.compactMap { name in
                attributes.first { $0.name == name }?.arguments?.trimmingCharacters(in: .whitespaces)
            }.first
            if let runtimeName {
                runtimeNamed[runtimeName, default: []].append(id)
            }
        }
        var named: Set<ClassName> = []
        var roots: [Root] = []
        for name in resources.flatMap(\.classNames) where named.insert(name).inserted {
            let classes: [SymbolID]
            var module: ModuleID?
            switch name {
            case .runtime(let runtimeName):
                classes = runtimeNamed[runtimeName, default: []]
            case .qualified(.product, let swiftName):
                classes = topLevel[swiftName, default: []]
            case .qualified(.named(let moduleName), let swiftName):
                guard let id = model.modules.firstIndex(of: moduleName) else {
                    continue
                }
                classes = topLevel[swiftName, default: []]
                module = id
            case .unresolved:
                continue
            }
            for id in classes {
                for definition in model.symbols[id].definitions
                where module.map(model.records[definition.location.record].modules.contains) ?? true {
                    roots.append(Root(symbol: id, location: definition.location))
                }
            }
        }
        return roots
    }

    /// A type that conforms, itself, through first-party protocols or through a superclass, to a protocol of a module
    /// in `discoveringModules` is a root: the module's framework finds it at run time.
    static func discoveredTypes(_ codebase: Codebase) -> [Root] {
        let model = codebase.model
        let conformances = Conformances(model)
        var roots: [Root] = []
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && [.struct, .class, .enum].contains(symbol.info.kind) {
            let discovered = sequence(first: id, next: model.superclass(of:)).contains { type in
                conformances.protocols(of: type).contains { protocolID in
                    model.symbols[protocolID].info.swiftModule.map(discoveringModules.contains) == true
                }
            }
            if discovered {
                roots.append(Root(symbol: id, location: symbol.definitions[0].location))
            }
        }
        return roots
    }

    /// Tests run: each XCTest class and test method, which the store marks `unitTest`, and each declaration a Swift
    /// Testing macro generates to build the `Testing.Test` the testing library finds at run time.
    ///
    /// The store marks what a macro generates as implicit, and a test's generated declarations are the only compiler-
    /// written ones that refer to `Testing.Test`; following them reaches the test function and its suite's
    /// initializer.
    static func testDeclarations(_ model: StoreModel) -> [Root] {
        var roots: [Root] = []
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && symbol.info.properties.contains(.unitTest) {
            roots.append(Root(symbol: id, location: symbol.definitions[0].location))
        }
        for use in model.uses where model.symbols[use.target].info.usr == "s:7Testing4TestV" {
            let user = model.symbols[use.user]
            if user.isDefined, user.isImplicit {
                roots.append(Root(symbol: use.user, location: user.definitions[0].location))
            }
        }
        return roots
    }

    /// What an ignore directive covers is used, with everything it uses: every declaration written in the
    /// declarations it is on, or in its file. The roots of each of `ignores`, in their order.
    static func ignoredDeclarations(_ codebase: Codebase, _ ignores: [Ignore]) -> [[Root]] {
        var definitions: [FileID: [Root]] = [:]
        for (id, symbol) in codebase.model.symbols.enumerated() {
            for definition in symbol.definitions {
                definitions[definition.file, default: []].append(Root(symbol: id, location: definition.location))
            }
        }
        return ignores.map { ignore in
            definitions[ignore.file, default: []].filter { ignore.covers($0.location.position) }
        }
    }

    /// The declarations code that writes `names`, the names of each module's declarations it may use, may refer to:
    /// each whose base name is among them, an initializer also when its type's name, `init` or `Self` is, and a
    /// subscript when `subscript` is. A type it names stands for its members, which code that only writes the type's
    /// name may call by other names, as through a typealias it declares. Each with the clauses that write a name that
    /// refers to it.
    static func namedDeclarations(
        _ model: StoreModel, _ names: [[String: Set<ClauseID>]]
    ) -> [SymbolID: Set<ClauseID>] {
        func baseName(_ symbol: SymbolID) -> String {
            String(model.symbols[symbol].info.name.prefix { $0 != "(" })
        }
        let candidates = model.symbols.indices.filter { id in
            let symbol = model.symbols[id]
            return symbol.isDefined && !symbol.isAccessor && symbol.info.kind != .parameter
                && symbol.info.kind != .extension && symbol.info.subkind != .swiftGenericTypeParam
        }
        var naming = [Set<ClauseID>](repeating: [], count: model.symbols.count)
        for id in candidates {
            let symbol = model.symbols[id]
            for definition in symbol.definitions {
                for module in model.records[definition.location.record].modules {
                    let names = names[module]
                    if symbol.info.kind == .constructor {
                        for name in ["init", "Self"] + (model.enclosingType(of: id).map { [baseName($0)] } ?? []) {
                            naming[id].formUnion(names[name, default: []])
                        }
                    } else {
                        naming[id].formUnion(names[baseName(id), default: []])
                    }
                }
            }
        }
        var named: [SymbolID: Set<ClauseID>] = [:]
        for id in candidates {
            let clauses = sequence(first: id, next: model.enclosingType(of:)).reduce(into: Set<ClauseID>()) {
                $0.formUnion(naming[$1])
            }
            if !clauses.isEmpty {
                named[id] = clauses
            }
        }
        return named
    }
}

/// A position in a first-party file.
struct FilePosition: Hashable {
    let file: FileID
    let position: Position
}

extension FilePosition {
    /// Where a definition is written.
    init(_ definition: StoreModel.Definition) {
        self.init(file: definition.file, position: definition.location.position)
    }
}

extension StoreModel {
    /// The superclass a class declares.
    func superclass(of type: SymbolID) -> SymbolID? {
        symbols[type].supertypes.first { symbols[$0].info.kind == .class }
    }
}

extension IndexSymbol {
    /// The module a Swift symbol is declared in, which its USR names after `s:`: for a member of an extension of
    /// another module's type, that type's module. `nil` for a symbol of the standard library or of another language,
    /// or for an extension.
    var swiftModule: String? {
        guard usr.hasPrefix("s:") else {
            return nil
        }
        let mangled = usr.dropFirst(2)
        let digits = mangled.prefix { ("0"..."9").contains($0) }
        guard let length = Int(digits), length > 0 else {
            return nil
        }
        return String(mangled.dropFirst(digits.count).prefix(length))
    }
}

/// What each type conforms to: the protocols it and its extensions declare, and those the protocols declare in turn.
struct Conformances {
    private let model: StoreModel
    private var extensions: [SymbolID: [SymbolID]] = [:]

    init(_ model: StoreModel) {
        self.model = model
        for (id, symbol) in model.symbols.enumerated() {
            if let type = symbol.extendedType {
                extensions[type, default: []].append(id)
            }
        }
    }

    /// The protocols `type` conforms to.
    func protocols(of type: SymbolID) -> [SymbolID] {
        var pending = [type] + extensions[type, default: []]
        var visited = Set(pending)
        var protocols: [SymbolID] = []
        while let declaring = pending.popLast() {
            for supertype in model.symbols[declaring].supertypes
            where model.symbols[supertype].info.kind == .protocol && visited.insert(supertype).inserted {
                protocols.append(supertype)
                pending.append(supertype)
            }
        }
        return protocols
    }

    /// Whether `type` conforms to the protocol whose USR is `usr`.
    func contains(_ type: SymbolID, _ usr: String) -> Bool {
        protocols(of: type).contains { model.symbols[$0].info.usr == usr }
    }
}
