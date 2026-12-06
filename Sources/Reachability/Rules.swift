import IndexStoreReader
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
            graph.keep(use.target, aliveWith: use.user, ships: codebase.ships(at: use.location))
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
    /// the one it overrides. One written in the class that calls neither `super.init` nor `self.init` runs the
    /// superclass's `init()` through the `super.init()` the compiler inserts, which the store does not record.
    static func superclassInitializers(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        var argumentlessInitializers: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && symbol.info.kind == .constructor && symbol.info.name == "init()" {
            if let type = symbol.parent {
                argumentlessInitializers[type, default: []].append(id)
            }
        }
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .constructor {
            guard let type = model.enclosingType(of: id), let superclass = model.superclass(of: type) else {
                continue
            }
            if symbol.isImplicit {
                for base in symbol.bases where model.symbols[base].parent == superclass {
                    graph.keep(base, aliveWith: id)
                }
            } else if codebase.declarations[id].contains(where: { !$0.delegates }) {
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
                graph.keep(id, aliveWith: owner)
            } else if symbol.info.kind == .enumConstant, let codingKeys = keys[owner],
                let type = model.symbols[codingKeys].parent, synthesizesCoding(type)
            {
                graph.keep(id, aliveWith: codingKeys)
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

    /// The attributes that expose a member to Objective-C.
    private static let objcAttributes: Set<String> = [
        "objc", "IBAction", "IBOutlet", "IBInspectable", "IBSegueAction", "NSManaged", "GKInspectable",
    ]

    /// A member visible to Objective-C lives with its type: a selector, key-value coding or Interface Builder can name
    /// it by string. The store gives a `c:` USR to each member the compiler exposes in a non-generic class that
    /// inherits from `NSObject`; in any other class, an attribute that exposes it marks it.
    static func objcMembers(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            let isExposed =
                symbol.info.usr.hasPrefix("c:")
                || codebase.declarations[id].contains { $0.attributes.contains { objcAttributes.contains($0.name) } }
            if isExposed, let type = model.enclosingType(of: id) {
                graph.keep(id, aliveWith: type)
            }
        }
    }

    /// The members the compiler calls on a type that carries each attribute, where the store records no use.
    private static let attributeCalledMembers: [String: Set<String>] = [
        // A wrapped property's accessors read `wrappedValue`, or the enclosing-instance subscript in its stead, and
        // its `$` name reads `projectedValue`.
        "propertyWrapper": ["wrappedValue", "projectedValue", "subscript(_enclosingInstance:wrapped:storage:)"],
        // Calling a value of the type calls one of these.
        "dynamicCallable": ["dynamicallyCall(withArguments:)", "dynamicallyCall(withKeywordArguments:)"],
    ]

    /// A `@propertyWrapper` or `@dynamicCallable` type keeps alive the members the compiler calls on it.
    static func attributeCalledMembers(_ codebase: Codebase, into graph: inout RetentionGraph) {
        let model = codebase.model
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            guard let type = model.enclosingType(of: id) else {
                continue
            }
            let attributes = codebase.declarations[type].flatMap(\.attributes)
            if attributes.contains(where: { attributeCalledMembers[$0.name]?.contains(symbol.info.name) == true }) {
                graph.keep(id, aliveWith: type)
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
            graph.keep(use.user, aliveWith: type)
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

    /// A type marked as its program's entry point runs when the program starts. It is a root, and so is the static
    /// `main()` the compiler calls on it: its own, else one a first-party superclass declares, else one an extension
    /// of a protocol it conforms to provides.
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
            let superclasses = sequence(first: id, next: model.superclass(of:)).dropFirst()
            let candidates = [id] + superclasses + conformances.protocols(of: id)
            if let main = candidates.lazy.compactMap({ mains[$0] }).first {
                roots += main.map { Root(symbol: $0, location: location) }
            }
        }
        return roots
    }

    /// The modules that run as programs: each compiles a file with top-level code, or a type in `entryPoints`.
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

    /// A type that conforms, itself or through first-party protocols, to a protocol of a module in
    /// `discoveringModules` is a root: the module's framework finds it at run time.
    static func discoveredTypes(_ codebase: Codebase) -> [Root] {
        let model = codebase.model
        let conformances = Conformances(model)
        var roots: [Root] = []
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && [.struct, .class, .enum].contains(symbol.info.kind) {
            let discovered = conformances.protocols(of: id).contains { protocolID in
                model.symbols[protocolID].info.swiftModule.map(discoveringModules.contains) == true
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
    /// declarations it is on, or in its file.
    static func ignoredDeclarations(_ codebase: Codebase, _ ignores: [Ignore]) -> [Root] {
        let byFile = Dictionary(grouping: ignores, by: \.file)
        var roots: [Root] = []
        for (id, symbol) in codebase.model.symbols.enumerated() {
            for definition in symbol.definitions
            where byFile[definition.file]?.contains(where: { $0.covers(definition.location.position) }) == true {
                roots.append(Root(symbol: id, location: definition.location))
            }
        }
        return roots
    }
}

extension StoreModel {
    /// The superclass a class declares.
    func superclass(of type: SymbolID) -> SymbolID? {
        symbols[type].supertypes.first { symbols[$0].info.kind == .class }
    }
}

extension IndexSymbol {
    /// The module a Swift symbol is declared in, which its USR names after `s:`; `nil` for a symbol of the standard
    /// library or of another language, or for an extension.
    fileprivate var swiftModule: String? {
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
