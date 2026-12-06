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

    /// A class's initializer runs one of its superclass's: an initializer the compiler synthesizes to inherit one runs
    /// the one it overrides, and any other may call the superclass's `init()` through an implicit `super.init()`, which
    /// the store does not record.
    static func superclassInitializers(_ model: StoreModel, into graph: inout RetentionGraph) {
        var argumentlessInitializers: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated()
        where symbol.isDefined && symbol.info.kind == .constructor && symbol.info.name == "init()" {
            if let type = symbol.parent {
                argumentlessInitializers[type, default: []].append(id)
            }
        }
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .constructor {
            guard let type = model.enclosingType(of: id) else {
                continue
            }
            for superclass in model.symbols[type].supertypes where model.symbols[superclass].info.kind == .class {
                for initializer in argumentlessInitializers[superclass, default: []] {
                    graph.keep(initializer, aliveWith: id)
                }
                if symbol.isImplicit {
                    for base in symbol.bases where model.symbols[base].parent == superclass {
                        graph.keep(base, aliveWith: id)
                    }
                }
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
        var roots = model.unattributedReferences.filter { isMainFile(model.records[$0.location.record].path) }
            .map { Root(symbol: $0.target, record: $0.location.record) }
        for (id, symbol) in model.symbols.enumerated() where symbol.info.kind == .variable && symbol.parent == nil {
            for definition in symbol.definitions where isMainFile(model.records[definition.location.record].path) {
                roots.append(Root(symbol: id, record: definition.location.record))
            }
        }
        return roots
    }

    /// Outside top-level code, a reference the store attributes to no declaration keeps its target alive: which
    /// declaration it is written in is unknown.
    static func unattributedReferences(_ model: StoreModel) -> [Root] {
        model.unattributedReferences.filter { !isMainFile(model.records[$0.location.record].path) }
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

    private static func isMainFile(_ path: String) -> Bool {
        path == "main.swift" || path.hasSuffix("/main.swift")
    }
}
