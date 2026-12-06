import Testing

@testable import SourceFacts

/// Positions worked by hand from each fixture: lines from 1, columns in UTF-8 bytes from 1.
struct DeclarationTests {
    @Test func everyKindIsAtTheTokenTheIndexDefinesItAt() {
        let facts = FileFacts(
            parsing: """
                struct S {
                    var a = 1, (b, c) = (2, 3)
                    var d: Int { 0 }
                    var e: Int {
                        get { 0 }
                        set {}
                        _modify { yield &a }
                    }
                    var f = 0 {
                        willSet {}
                        didSet {}
                    }
                    subscript(i: Int) -> Int { 0 }
                    func g() {}
                    static func + (l: S, r: S) -> S { l }
                    typealias A = Int
                }
                class C {
                    init() {}
                    init?(x: Int) {}
                    deinit {}
                }
                enum E {
                    case h, i(Int)
                }
                actor Ac {}
                protocol P {
                    associatedtype Q
                }
                extension S.Inner {}
                extension [Int] {}
                extension Int? {}
                extension [String: Int] {}
                infix operator <~>
                @freestanding(expression) macro m() = #externalMacro(module: "M", type: "T")
                func `default`() {}
                precedencegroup Tight { higherThan: AdditionPrecedence }
                """)
        #expect(
            facts.declarations.map(Named.init) == [
                Named(.struct, "S", 1, 8),
                Named(.variable, "a", 2, 9),
                Named(.variable, "b", 2, 17),
                Named(.variable, "c", 2, 20),
                Named(.variable, "d", 3, 9),
                Named(.accessor, "get", 3, 16),
                Named(.variable, "e", 4, 9),
                Named(.accessor, "get", 5, 9),
                Named(.accessor, "set", 6, 9),
                Named(.accessor, "_modify", 7, 9),
                Named(.variable, "f", 9, 9),
                Named(.accessor, "willSet", 10, 9),
                Named(.accessor, "didSet", 11, 9),
                Named(.subscript, "subscript", 13, 5),
                Named(.accessor, "get", 13, 30),
                Named(.function, "g", 14, 10),
                Named(.function, "+", 15, 17),
                Named(.typealias, "A", 16, 15),
                Named(.class, "C", 18, 7),
                Named(.initializer, "init", 19, 5),
                Named(.initializer, "init", 20, 5),
                Named(.deinitializer, "deinit", 21, 5),
                Named(.enum, "E", 23, 6),
                Named(.enumCase, "h", 24, 10),
                Named(.enumCase, "i", 24, 13),
                Named(.actor, "Ac", 26, 7),
                Named(.protocol, "P", 27, 10),
                Named(.associatedType, "Q", 28, 20),
                Named(.extension, "S.Inner", 30, 13),
                Named(.extension, "[Int]", 31, 11),
                Named(.extension, "Int?", 32, 14),
                Named(.extension, "[String: Int]", 33, 11),
                Named(.operator, "<~>", 34, 16),
                Named(.macro, "m", 35, 33),
                Named(.function, "default", 36, 6),
                Named(.precedenceGroup, "Tight", 37, 17),
            ])
    }

    @Test func rangesNestAndSharedSyntaxGoesToTheFirstName() {
        let facts = FileFacts(
            parsing: """
                @objc public final class K: NSObject {
                    var a = 1, b = 2
                    var (c, d) = (3, 4)
                    func f(x: Int) {
                        func local() {}
                    }
                    var g: Int {
                        get { 0 }
                    }
                }
                enum E { case p, q(Int) }
                """)
        #expect(
            facts.declarations.map(Placed.init) == [
                Placed("K", 1, 1, 10, 2, parent: nil),
                Placed("a", 2, 5, 2, 14, parent: 0),
                Placed("b", 2, 16, 2, 21, parent: 0),
                Placed("c", 3, 5, 3, 24, parent: 0),
                Placed("d", 3, 13, 3, 14, parent: 0),
                Placed("f", 4, 5, 6, 6, parent: 0),
                Placed("local", 5, 9, 5, 24, parent: 5, isLocal: true),
                Placed("g", 7, 5, 9, 6, parent: 0),
                Placed("get", 8, 9, 8, 18, parent: 7),
                Placed("E", 11, 1, 11, 26, parent: nil),
                Placed("p", 11, 10, 11, 16, parent: 9),
                Placed("q", 11, 18, 11, 24, parent: 9),
            ])
    }

    @Test func declarationsAreInTheOrderTheirRangesStart() {
        let facts = FileFacts(
            parsing: """
                struct S {
                    @Wrapper({ func g() { func h() {} } }) var (a, b) = (1, 2)
                }
                """)
        #expect(
            facts.declarations.map { "\($0.name) \($0.range.lowerBound.column) \($0.parent.map(String.init) ?? "-")" }
                == [
                    "S 1 -", "a 5 0", "g 16 1", "h 27 2", "b 52 0",
                ])
    }

    @Test func declarationsInsideCodeAreLocal() {
        let facts = FileFacts(
            parsing: """
                func outer() {
                    let a = 1
                    struct Inner { func method() {} }
                }
                var v: Int = { let b = 2; return b }()
                var w: Int { let c = 3; return c }
                func defaults(x: () -> Void = { func d() {} }) {}
                if true { func e() {} }
                switch 1 { default: func f() {} }
                """)
        #expect(
            facts.declarations.map { "\($0.name) \(spelled($0.scope))" } == [
                "outer outside", "a in", "Inner in", "method in", "v outside", "b in", "w outside", "get outside",
                "c in", "defaults outside", "d unreferenced", "e unreferenced", "f unreferenced",
            ])
    }

    @Test func codeThatRunsCallsALocalFunctionOrTakesItAsAValue() {
        let facts = FileFacts(
            parsing: """
                func outer() {
                    func called() { viaCalled() }
                    func viaCalled() {}
                    func taken() { viaTaken() }
                    func viaTaken() {}
                    func recursive() { recursive() }
                    func uncalled() { onlyFromUncalled(); _ = takenOnlyByUncalled }
                    func onlyFromUncalled() {}
                    func takenOnlyByUncalled() {}
                    func calledAndTaken() {}
                    called()
                    _ = [taken, calledAndTaken]
                    calledAndTaken()
                }
                """)
        #expect(
            facts.declarations.dropFirst().map { "\($0.name) \(spelled($0.scope))" } == [
                "called called", "viaCalled called", "taken value", "viaTaken called", "recursive unreferenced",
                "uncalled unreferenced", "onlyFromUncalled unreferenced", "takenOnlyByUncalled unreferenced",
                "calledAndTaken value",
            ])
    }

    @Test func selectorsAndCallsThroughSugaredTypesAreWhereTheyAreWritten() {
        let facts = FileFacts(
            parsing: """
                let s = #selector(T.act(_:))
                let a = [Int](repeating: 0, count: f(1)) + { [1] }() + g.h(2)
                let b = (Swift.Int?)(x: 1, 2) {} y: {}
                let c = [K: [V]].init() + (A, B)?(z: 1) + Any?(w: 0) + h?(1)
                """)
        #expect(facts.selectors == [Position(line: 1, column: 9)..<Position(line: 1, column: 29)])
        #expect(
            facts.sugaredTypeCalls.map { call in
                "\(call.position.line):\(call.position.column) \(call.sugar) "
                    + "\(call.wrappedType.map { "\($0.line):\($0.column)" } ?? "-") "
                    + "\(call.arguments.map { $0.map { "\($0)" }.joined(separator: ",") } ?? "init")"
            } == [
                #"2:9 array 2:10 labeled(Optional("repeating")),labeled(Optional("count"))"#,
                #"3:10 optional 3:16 labeled(Optional("x")),labeled(nil),trailingClosure,labeled(Optional("y"))"#,
                "4:9 dictionary 4:10 init",
                #"4:27 optional 4:28 labeled(Optional("z"))"#,
                #"4:43 optional - labeled(Optional("w"))"#,
                "4:56 optional 4:56 labeled(nil)",
            ])
    }

    @Test func aDeclarationInAnABIAttributeIsNotOneOfTheFiles() {
        let facts = FileFacts(parsing: "@abi(func oldName(x: Int)) func newName(x: Int) {}")
        #expect(facts.declarations.map(\.name) == ["newName"])
    }

    @Test func attributesModifiersAndInheritanceAreAsWritten() {
        let facts = FileFacts(
            parsing: """
                @objc(Named) @available(*, deprecated) public final class K: NSObject, @unchecked Sendable {
                    private(set) static var count = 0
                    @IBAction nonisolated func tap(_ sender: Any) {}
                    @Foo() override required convenience init() {}
                    var value: Int { mutating get { 0 } }
                }
                enum E: Int { indirect case a }
                protocol P: AnyObject { associatedtype T: Equatable, Hashable }
                extension K: P {}
                """)
        let written = facts.declarations.map { declaration in
            Written(
                declaration.name,
                attributes: declaration.attributes.map { "\($0.name)(\($0.arguments ?? "-"))" },
                modifiers: declaration.modifiers.map { "\($0.name)(\($0.detail ?? "-"))" },
                inheritance: declaration.inheritance.map { "\($0.name) \($0.position.line):\($0.position.column)" })
        }
        #expect(
            written == [
                Written(
                    "K", attributes: ["objc(Named)", "available(*, deprecated)"], modifiers: ["public(-)", "final(-)"],
                    inheritance: ["NSObject 1:62", "@unchecked Sendable 1:83"]),
                Written("count", modifiers: ["private(set)", "static(-)"]),
                Written("tap", attributes: ["IBAction(-)"], modifiers: ["nonisolated(-)"]),
                Written("init", attributes: ["Foo()"], modifiers: ["override(-)", "required(-)", "convenience(-)"]),
                Written("value"),
                Written("get", modifiers: ["mutating(-)"]),
                Written("E", inheritance: ["Int 7:9"]),
                Written("a", modifiers: ["indirect(-)"]),
                Written("P", inheritance: ["AnyObject 8:13"]),
                Written("T", inheritance: ["Equatable 8:43", "Hashable 8:54"]),
                Written("K", inheritance: ["P 9:14"]),
            ])
    }

    @Test func keywordsAttributesInheritedTypesImplementationsAndUntypedValuesAreWhereTheyAreWritten() {
        let facts = FileFacts(
            parsing: """
                @objc(Named) public final class K: Base<Int>, P {
                    public private(set) var a: Int = make()
                    open var b = make()
                    var c: Int { 0 }
                    func f(x: Int = 1) -> Int { x }
                    subscript(i: Int) -> Int { get { i } }
                }
                public extension K { func g() {} }
                """)
        func range(_ start: (Int, Int), _ end: (Int, Int)) -> Range<Position> {
            Position(line: start.0, column: start.1)..<Position(line: end.0, column: end.1)
        }
        let declarations = facts.declarations
        #expect(declarations.map(\.name) == ["K", "a", "b", "c", "get", "f", "subscript", "get", "K", "g"])
        #expect(
            declarations.map { $0.modifiers.map { "\($0.name) \($0.position.line):\($0.position.column)" } } == [
                ["public 1:14", "final 1:21"], ["public 2:5", "private 2:12"], ["open 3:5"], [], [], [], [], [], [
                    "public 8:1"
                ], [],
            ])
        #expect(declarations[0].attributes.map(\.range) == [range((1, 1), (1, 13))])
        #expect(declarations[0].inheritance.map(\.range) == [range((1, 36), (1, 45)), range((1, 47), (1, 48))])
        #expect(
            declarations.map(\.implementation) == [
                [range((1, 49), (7, 2))], [range((2, 38), (2, 44))], [], [range((4, 16), (4, 21))],
                [range((4, 16), (4, 21))], [range((5, 31), (5, 36))], [range((6, 30), (6, 43))],
                [range((6, 36), (6, 41))], [range((8, 20), (8, 35))], [range((8, 31), (8, 33))],
            ])
        let untyped: [Range<Position>?] = [nil, nil, range((3, 18), (3, 24)), nil, nil, nil, nil, nil, nil, nil]
        #expect(declarations.map(\.untypedInitialValue) == untyped)
    }

    @Test func genericParametersAreThoseADeclarationsOwnClauseDeclares() {
        let facts = FileFacts(
            parsing: """
                struct Box<Element, `Key`: Hashable> {
                    func map<T>(_ transform: (Element) -> T) -> Box<T> { fatalError() }
                    init<each V>(_ values: repeat each V) {}
                    subscript<I: BinaryInteger>(i: I) -> Element { fatalError() }
                    func plain() {}
                }
                typealias Pair<A> = (A, A)
                """)
        #expect(
            facts.declarations.map { "\($0.name) \($0.genericParameters.joined(separator: " "))" } == [
                "Box Element Key", "map T", "init V", "subscript I", "get ", "plain ", "Pair A",
            ])
    }

    @Test func bodiesTellRequirementsAndStubsFromCode() {
        let facts = FileFacts(
            parsing: """
                protocol P {
                    func requirement()
                    var property: Int { get set }
                }
                struct S {
                    let stored = 1
                    init() { fatalError("unused") }
                    func empty() {}
                    func stub() { Swift.preconditionFailure() }
                    func more() { print(1); fatalError() }
                    func tried() { try f() }
                    var computed: Int { fatalError() }
                    var both: Int { get { fatalError() } set { fatalError() } }
                    var mixed: Int { get { fatalError() } set { abort() } }
                    subscript(i: Int) -> Int { get }
                }
                """)
        #expect(
            facts.declarations.map { "\($0.name) \($0.body)" } == [
                "P none", "requirement none", "property none", "get none", "set none",
                "S none", "stored none", #"init onlyCall("fatalError")"#, "empty code",
                #"stub onlyCall("Swift.preconditionFailure")"#, "more code", "tried code",
                #"computed onlyCall("fatalError")"#, #"get onlyCall("fatalError")"#,
                #"both onlyCall("fatalError")"#, #"get onlyCall("fatalError")"#, #"set onlyCall("fatalError")"#,
                "mixed code", #"get onlyCall("fatalError")"#, #"set onlyCall("abort")"#,
                "subscript none", "get none",
            ])
    }

    @Test func anAttributeIsWhereItsNameOrItsLastNameIs() {
        let facts = FileFacts(parsing: "@objc  @AppIntents.Parameter(title: \"t\") var a = 1")
        #expect(
            facts.declarations[0].attributes.map { "\($0.name) \($0.position.line):\($0.position.column)" } == [
                "objc 1:2", "AppIntents.Parameter 1:20",
            ])
    }

    @Test func anInitializerDelegatesWhenItsOwnBodyCallsSuperOrSelfInit() {
        let facts = FileFacts(
            parsing: """
                class C: B {
                    init(a: Int) { super.init(a: a) }
                    convenience init() { try! self.init(a: 0) }
                    init(b: Int) { if b > 0 { super.init() } else { super.init(a: b) } }
                    init(c: Int) { let other = B(a: c); print(other) }
                    init(d: Int) { _ = Self.init(a: d) }
                    init(e: Int) {
                        class Local: B { override init() { super.init() } }
                    }
                    func f() { super.init() }
                }
                """)
        #expect(
            facts.declarations.filter { $0.kind == .initializer || $0.kind == .function }.map {
                "\($0.name)(\($0.parameters.map { "\($0.label ?? "_"):" }.joined())) \($0.delegates)"
            } == [
                "init(a:) true", "init() true", "init(b:) true", "init(c:) false", "init(d:) false", "init(e:) false",
                "init() true", "f() false",
            ])
    }

    @Test func theInnermostDeclarationContainsAPosition() {
        let facts = FileFacts(
            parsing: """
                @Wrapper(Foo.self) struct S<T> where T: P {
                    var (a, b): (Int, Int) = (1, 2)
                    func f(x: Int) -> Int {
                        x
                    }
                }
                enum E { case c(Payload), d }
                """)
        let names = facts.declarations.map(\.name)
        func innermost(_ line: Int, _ column: Int) -> String? {
            facts.innermostDeclaration(containing: Position(line: line, column: column)).map { names[$0] }
        }
        #expect(innermost(1, 10) == "S")  // an attribute's argument
        #expect(innermost(1, 41) == "S")  // a constraint
        #expect(innermost(2, 10) == "a")
        #expect(innermost(2, 13) == "b")
        #expect(innermost(2, 17) == "a")  // the type annotation the names share
        #expect(innermost(3, 15) == "f")  // a parameter's type
        #expect(innermost(4, 9) == "f")
        #expect(innermost(6, 1) == "S")
        #expect(innermost(7, 17) == "c")  // an associated value's type
        #expect(innermost(7, 27) == "d")
        #expect(innermost(7, 29) == "E")
        #expect(innermost(8, 1) == nil)
    }
}

/// A declaration's kind, name and name position.
struct Named: Equatable, CustomStringConvertible {
    let kind: Declaration.Kind
    let name: String
    let position: Position

    init(_ kind: Declaration.Kind, _ name: String, _ line: Int, _ column: Int) {
        self.kind = kind
        self.name = name
        position = Position(line: line, column: column)
    }

    init(_ declaration: Declaration) {
        kind = declaration.kind
        name = declaration.name
        position = declaration.namePosition
    }

    var description: String { "\(kind) \(name) \(position.line):\(position.column)" }
}

private func spelled(_ scope: Declaration.Scope) -> String {
    switch scope {
    case .outsideCode: "outside"
    case .inCode: "in"
    case .localFunction(.unreferenced): "unreferenced"
    case .localFunction(.called): "called"
    case .localFunction(.asValue): "value"
    }
}

/// A declaration's name, range, parent and locality.
struct Placed: Equatable, CustomStringConvertible {
    let name: String
    let range: Range<Position>
    let parent: Int?
    let isLocal: Bool

    init(
        _ name: String, _ startLine: Int, _ startColumn: Int, _ endLine: Int, _ endColumn: Int, parent: Int?,
        isLocal: Bool = false
    ) {
        self.name = name
        range = Position(line: startLine, column: startColumn)..<Position(line: endLine, column: endColumn)
        self.parent = parent
        self.isLocal = isLocal
    }

    init(_ declaration: Declaration) {
        name = declaration.name
        range = declaration.range
        parent = declaration.parent
        isLocal = declaration.isLocal
    }

    var description: String {
        let start = range.lowerBound
        let end = range.upperBound
        return "\(name) \(start.line):\(start.column)..<\(end.line):\(end.column)"
            + " parent \(parent.map(String.init) ?? "-") \(isLocal ? "local" : "")"
    }
}

/// A declaration's name and the attributes, modifiers and inherited types written on it, each inherited type with
/// where its name is.
struct Written: Equatable {
    let name: String
    let attributes: [String]
    let modifiers: [String]
    let inheritance: [String]

    init(_ name: String, attributes: [String] = [], modifiers: [String] = [], inheritance: [String] = []) {
        self.name = name
        self.attributes = attributes
        self.modifiers = modifiers
        self.inheritance = inheritance
    }
}
