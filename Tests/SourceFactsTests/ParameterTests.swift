import Testing

@testable import SourceFacts

struct ParameterTests {
    @Test func labelsNamesAndPositionsFollowEachParameterForm() {
        let facts = FileFacts(
            parsing: """
                func f(a: Int, _ b: Int, c d: Int, _: Int, e _: Int) {}
                struct S {
                    subscript(i: Int, j k: Int, _ l: Int) -> Int { 0 }
                    init(m: Int) {}
                    var v: Int { get { 0 } set(n) {} }
                }
                enum E { case x(Int, y: Int, _ z: Int) }
                macro m(_ o: Int) = #externalMacro(module: "M", type: "T")
                """)
        #expect(
            facts.declarations.filter { !$0.parameters.isEmpty }.map { declaration in
                "\(declaration.name) [\(declaration.parameters.map(spelled).joined(separator: ", "))]"
            }
                == [
                    "f [a a 1:8 unused, - b 1:18 unused, c d 1:28 unused, - - 1:36, e - 1:46]",
                    "subscript [- i 3:15 unused, j k 3:25 unused, - l 3:35 unused]",
                    "init [m m 4:10 unused]",
                    "set [- n 5:32 unused]",
                    "x [- - 7:17, y y 7:22, - z 7:32]",
                    "m [- o 8:11]",
                ])
    }

    @Test func aDefaultValueThatExpandsAMacroIsNamed() {
        let facts = FileFacts(
            parsing: """
                func f(i: isolated (any Actor)? = #isolation, f: String = #fileID, n: Int = 1, m: Int = max(1, 2)) {}
                """)
        #expect(facts.declarations[0].parameters.map(\.defaultMacro) == ["isolation", "fileID", nil, nil])
    }

    @Test func aParameterOfADeclarationWithoutABodyHasNoUsage() {
        let facts = FileFacts(
            parsing: """
                protocol P {
                    func f(x: Int)
                    init(y: Int)
                    subscript(z: Int) -> Int { get }
                }
                """)
        #expect(facts.declarations.flatMap(\.parameters).map(\.isUsed) == [nil, nil, nil])
    }

    /// The first parameter of the first declaration with parameters, as each fixture's body leaves it.
    @Test(arguments: [
        // Uses.
        Usage("func f(x: Int) { print(x) }", used: true),
        Usage(#"func f(x: Int) { print("\(x)") }"#, used: true),
        Usage("func f(x: Int) { _ = { [x] in } }", used: true),
        Usage("func f(x: AnyObject) { _ = { [weak x] in } }", used: true),
        Usage("func f(x: Int) { _ = { [y = x] in y } }", used: true),
        Usage("func f(x: Int?) { if let x {} }", used: true),
        Usage("func f(x: Int?) { guard let x else { return } }", used: true),
        Usage("func f(x: Int?) { while let x { _ = x } }", used: true),
        Usage("func f(x: Int?) { if let x = x { _ = x } }", used: true),
        Usage("func f(x: Int?) { guard let y = x else { return } }", used: true),
        Usage("func f(x: Int) { let x = x + 1; _ = x }", used: true),
        Usage("func f(x: Int) { print(x); let x = 2; _ = x }", used: true),
        Usage("func f(x: Int?) { if let x = other { _ = x } else { _ = x } }", used: true),
        Usage("func f(x: Int?) { guard let x = other else { _ = x; return } }", used: true),
        Usage("func f(x: [Int]) { for x in x {} }", used: true),
        Usage("func f(x: Int) { switch v { case x: break; default: break } }", used: true),
        Usage("func f(x: Int) { if case .some(x) = v {} }", used: true),
        Usage("func f(x: Int) { _ = { x } }", used: true),
        Usage("func f(x: Int) { func g() { _ = x } }", used: true),
        Usage("func f(x: Int) { _ = \\[Int].[x] }", used: true),
        Usage("func f(x: inout Int) { x = 1 }", used: true),
        Usage("func f(x: Int) { _ = x.description }", used: true),
        Usage("func f(@Binding x: Int) { _ = $x }", used: true),
        Usage("func f(x: Int) {\n#if DEBUG\nprint(x)\n#endif\n}", used: true),
        Usage("func f(x: Int) {\n#if DEBUG\nlet x = 1\n#endif\n_ = x\n}", used: true),
        Usage("func f(x: Int) { do { _ = x } catch {} }", used: true),
        Usage("init(x: Int) { self.x = x }", used: true),
        Usage("struct S { subscript(x: Int) -> Int { get { x } set {} } }", used: true),
        Usage("var v: Int { get { 0 } set(x) { print(x) } }", used: true),
        // Not uses.
        Usage("func f(x: Int) {}", used: false),
        Usage("func f(x: Int) { _ = other.x }", used: false),
        Usage("func f(x: Int) { let e: E = .x }", used: false),
        Usage("func f(x: Int) { _ = \\S.x }", used: false),
        Usage("func f(x: Int) { g(x: 1) }", used: false),
        Usage(#"func f(x: Int) { print("x") }"#, used: false),
        Usage("func f(x: Int) { let x = 1; _ = x }", used: false),
        Usage("func f(x: Int) { var (x, y) = (1, 2); _ = (x, y) }", used: false),
        Usage("func f(x: Int) { _ = { (x: Int) in x } }", used: false),
        Usage("func f(x: Int) { _ = { x in x } }", used: false),
        Usage("func f(x: Int) { _ = { [x = 1] in x } }", used: false),
        Usage("func f(x: Int) { if let x = other { _ = x } }", used: false),
        Usage("func f(x: Int) { guard let x = other else { return }; _ = x }", used: false),
        Usage("func f(x: Int) { while let x = next() { _ = x } }", used: false),
        Usage("func f(x: Int) { if case let .some(x) = v { _ = x } }", used: false),
        Usage("func f(x: Int) { for x in xs { _ = x } }", used: false),
        Usage("func f(x: Int) { for case let .some(x) in xs { _ = x } }", used: false),
        Usage("func f(x: Int) { switch v { case let x: _ = x } }", used: false),
        Usage("func f(x: Int) { switch v { case .some(let x): _ = x; default: break } }", used: false),
        Usage("func f(x: Int) { switch v { case let .some(x) where x > 0: _ = x; default: break } }", used: false),
        Usage("func f(x: Int) { do {} catch let x { _ = x } }", used: false),
        Usage("func f(error: Int) { do {} catch { _ = error } }", used: false),
        Usage("func f(x: Int) { func g(x: Int) { _ = x } }", used: false),
        Usage("func f(x: Int) { _ = x(); func x() -> Int { 1 } }", used: false),
        Usage("func f(x: Int) { struct L { var x = 0; func g() { _ = x } } }", used: false),
        Usage("struct S { subscript(newValue: Int) -> Int { get { 0 } set { _ = newValue } } }", used: false),
    ])
    func aBodyUsesAParameterWhereItsNameResolvesToIt(_ usage: Usage) throws {
        let facts = FileFacts(parsing: usage.source)
        let declaration = try #require(facts.declarations.first { !$0.parameters.isEmpty })
        #expect(declaration.parameters[0].isUsed == usage.used)
    }
}

struct Usage: Sendable, CustomTestStringConvertible {
    let source: String
    let used: Bool

    init(_ source: String, used: Bool) {
        self.source = source
        self.used = used
    }

    var testDescription: String { source }
}

/// A parameter as `label name line:column usage`, `-` for an absent label or name.
func spelled(_ parameter: Parameter) -> String {
    let usage = parameter.isUsed.map { $0 ? " used" : " unused" } ?? ""
    return "\(parameter.label ?? "-") \(parameter.name ?? "-") \(parameter.position.line):\(parameter.position.column)"
        + usage
}
