/// The rules that decide what keeps a first-party declaration alive, each stated over what the store records.
///
/// A rule either adds to the retention graph or names roots. Where the store cannot tell whether a declaration is
/// alive, the rule keeps it alive.
enum Rules {
    /// A declaration a root keeps alive, and the record the root is in, whose modules decide whether only tests run it.
    struct Root {
        let symbol: SymbolID
        let record: RecordID
    }

    /// A reference keeps its target alive while the declaration it is written in is alive; so does a type or an
    /// extension keep the supertypes and protocols it declares, and an extension its type.
    static func references(_ model: StoreModel, into graph: inout RetentionGraph) {
        for use in model.uses {
            graph.keep(use.target, aliveWith: use.user)
        }
    }

    /// A member keeps alive the declaration it belongs to, and a type keeps its extensions alive, so that the
    /// conformances they declare hold. Belonging to a type does not by itself keep a member alive.
    static func membership(_ model: StoreModel, into graph: inout RetentionGraph) {
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            if let parent = symbol.parent {
                graph.keep(parent, aliveWith: id)
            }
            if let type = symbol.extendedType {
                graph.keep(id, aliveWith: type)
            }
        }
    }

    /// An override or a witness is alive while both its type and the declaration it overrides or witnesses are, so
    /// that a used requirement keeps alive only the witnesses of used conformers. A base outside the analyzed code is
    /// always alive, so a member overriding or witnessing one lives with its type.
    static func overridesAndWitnesses(_ model: StoreModel, into graph: inout RetentionGraph) {
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            let type = model.enclosingType(of: id)
            for base in symbol.bases {
                if let type {
                    graph.keep(id, aliveWithBoth: type, and: base)
                } else {
                    graph.keep(id, aliveWith: base)
                }
            }
        }
    }

    /// A class's initializer runs one of its superclass's. One the compiler synthesizes to inherit an initializer runs
    /// the one it overrides. One written in the class that calls no initializer of the class or a superclass runs the
    /// superclass's `init()` through the `super.init()` the compiler inserts, which the store does not record.
    static func superclassInitializers(_ model: StoreModel, into graph: inout RetentionGraph) {
        func superclass(of type: SymbolID) -> SymbolID? {
            model.symbols[type].supertypes.first { model.symbols[$0].info.kind == .class }
        }
        var argumentlessInitializers: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && symbol.info.kind == .constructor && symbol.info.name == "init()" {
            if let type = symbol.parent {
                argumentlessInitializers[type, default: []].append(id)
            }
        }
        var delegatingInitializers: Set<SymbolID> = []
        for use in model.uses
        where model.symbols[use.user].info.kind == .constructor && model.symbols[use.target].info.kind == .constructor {
            guard let target = model.enclosingType(of: use.target) else {
                continue
            }
            var type = model.enclosingType(of: use.user)
            while let candidate = type, candidate != target {
                type = superclass(of: candidate)
            }
            if type != nil {
                delegatingInitializers.insert(use.user)
            }
        }
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .constructor {
            guard let type = model.enclosingType(of: id), let superclass = superclass(of: type) else {
                continue
            }
            if symbol.isImplicit {
                for base in symbol.bases where model.symbols[base].parent == superclass {
                    graph.keep(base, aliveWith: id)
                }
            } else if !delegatingInitializers.contains(id) {
                for initializer in argumentlessInitializers[superclass, default: []] {
                    graph.keep(initializer, aliveWith: id)
                }
            }
        }
    }

    /// An enumeration that conforms to `CaseIterable` keeps its cases alive: the `allCases` the compiler synthesizes
    /// names each one.
    static func caseIterableCases(_ model: StoreModel, into graph: inout RetentionGraph) {
        let conformances = Conformances(model)
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .enumConstant {
            if let type = symbol.parent, conformances.contains(type, "s:s12CaseIterableP") {
                graph.keep(id, aliveWith: type)
            }
        }
    }

    /// An enumeration with a raw type keeps its cases alive: the `init(rawValue:)` the compiler synthesizes makes each
    /// one.
    ///
    /// The store records a raw type as a `baseOf` of the enumeration, as it records each protocol the enumeration
    /// declares; an enumeration has no superclass, so a supertype that is not a protocol is its raw type.
    static func rawValueCases(_ model: StoreModel, into graph: inout RetentionGraph) {
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .enumConstant {
            if let type = symbol.parent,
                model.symbols[type].supertypes.contains(where: { model.symbols[$0].info.kind != .protocol })
            {
                graph.keep(id, aliveWith: type)
            }
        }
    }

    /// A type that conforms to `Encodable` or `Decodable` and leaves that direction to the compiler keeps alive what
    /// the synthesized members name: its stored instance properties, or an enumeration's cases, and its `CodingKeys`,
    /// with that enumeration's cases. A type that defines `encode(to:)` synthesizes no encoding, and one that defines
    /// `init(from:)` no decoding.
    ///
    /// The store names the enumeration a `CodingKeys` typealias stands for only in a reference it attributes to no
    /// declaration, so that enumeration's cases are left to the other rules.
    static func synthesizedCoding(_ model: StoreModel, into graph: inout RetentionGraph) {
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
                graph.keep(id, aliveWith: owner)
            } else if symbol.info.kind == .enumConstant, isCodingKeys(model.symbols[owner]),
                let type = model.symbols[owner].parent, synthesizesCoding(type)
            {
                graph.keep(id, aliveWith: owner)
            }
        }
    }

    /// A deinitializer lives with its class, and an accessor with its property or subscript.
    static func deinitializersAndAccessors(_ model: StoreModel, into graph: inout RetentionGraph) {
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            if symbol.isAccessor, let owner = symbol.parent {
                graph.keep(id, aliveWith: owner)
            } else if symbol.info.kind == .destructor, let type = model.enclosingType(of: id) {
                graph.keep(id, aliveWith: type)
            }
        }
    }

    /// A member visible to Objective-C lives with its type: a selector, key-value coding or Interface Builder can name
    /// it by string. The store gives such a member a `c:` USR.
    static func objcMembers(_ model: StoreModel, into graph: inout RetentionGraph) {
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.usr.hasPrefix("c:") {
            if let type = model.enclosingType(of: id) {
                graph.keep(id, aliveWith: type)
            }
        }
    }

    /// Top-level code runs: in a `main.swift`, each reference outside a declaration, and each top-level variable,
    /// whose initializer runs in order with that code.
    static func topLevelCode(_ model: StoreModel) -> [Root] {
        var roots = model.unattributedReferences.filter { model.records[$0.location.record].isMainFile }
            .map { Root(symbol: $0.target, record: $0.location.record) }
        for (id, symbol) in model.symbols.enumerated() where symbol.info.kind == .variable && symbol.parent == nil {
            for definition in symbol.definitions where model.records[definition.location.record].isMainFile {
                roots.append(Root(symbol: id, record: definition.location.record))
            }
        }
        return roots
    }

    /// Outside top-level code, a reference the store attributes to no declaration keeps its target alive: which
    /// declaration it is written in is unknown.
    static func unattributedReferences(_ model: StoreModel) -> [Root] {
        model.unattributedReferences.filter { !model.records[$0.location.record].isMainFile }
            .map { Root(symbol: $0.target, record: $0.location.record) }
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
            roots.append(Root(symbol: id, record: symbol.definitions[0].location.record))
        }
        for use in model.uses where model.symbols[use.target].info.usr == "s:7Testing4TestV" {
            let user = model.symbols[use.user]
            if user.isDefined, user.isImplicit {
                roots.append(Root(symbol: use.user, record: user.definitions[0].location.record))
            }
        }
        return roots
    }
}

/// What each type conforms to: the protocols it and its extensions declare, and those the protocols declare in turn.
private struct Conformances {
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

    /// Whether `type` conforms to the protocol whose USR is `usr`.
    func contains(_ type: SymbolID, _ usr: String) -> Bool {
        var pending = [type] + extensions[type, default: []]
        var visited = Set(pending)
        while let declaring = pending.popLast() {
            for supertype in model.symbols[declaring].supertypes where model.symbols[supertype].info.kind == .protocol {
                if model.symbols[supertype].info.usr == usr {
                    return true
                }
                if visited.insert(supertype).inserted {
                    pending.append(supertype)
                }
            }
        }
        return false
    }
}
