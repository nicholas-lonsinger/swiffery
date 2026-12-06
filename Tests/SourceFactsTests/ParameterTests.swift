import Foundation
import Testing

@testable import IndexStoreReader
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

    @Test func anOperatorsParametersTakeNoLabel() {
        let facts = FileFacts(
            parsing: """
                struct S {
                    static func +++ (lhs: S, rhs: S) -> S { lhs }
                    static prefix func --- (operand: S) -> S { operand }
                }
                """)
        #expect(facts.declarations.flatMap(\.parameters).map(\.label) == [nil, nil, nil])
    }

    @Test func aParameterKeepsTheSpecifiersWrittenBeforeItsType() {
        let facts = FileFacts(
            parsing: """
                func f(
                    a: isolated (any Actor)? = #isolation, b: borrowing T, c: consuming T, d: inout Int, e: sending T,
                    g: @escaping () -> Void, h: __owned T, i: Int, j: isolated A
                ) {}
                enum E { case x(Int) }
                """)
        #expect(
            facts.declarations.flatMap(\.parameters).map(\.specifiers) == [
                ["isolated"], ["borrowing"], ["consuming"], ["inout"], ["sending"], [], ["__owned"], [], ["isolated"],
                [],
            ])
    }

    @Test func aParameterKeepsItsTypeAsWrittenLessItsSpecifiersAndAttributes() {
        let facts = FileFacts(
            parsing: """
                func f(a: T.Type, b: inout [Int], c: @escaping (Int) -> Void, d: Int..., e: isolated (any Actor)?) {}
                var v: Int { get { 0 } set(n) {} }
                enum E { case x(Int, y: String) }
                """)
        #expect(
            facts.declarations.flatMap(\.parameters).map(\.type) == [
                "T.Type", "[Int]", "(Int) -> Void", "Int", "(any Actor)?", nil, "Int", "String",
            ])
    }

    @Test func aParameterKeepsTheNamesItsTypeWritesAndWhetherAWrapperIsWritten() {
        let facts = FileFacts(
            parsing: """
                func f<T>(
                    a: [T], b: T.Type, c: Dictionary<String, T.Element>, d: (Int) -> T?, @Wrapper e: Int,
                    f: some Sequence<T>
                ) -> Set<T> { [] }
                """)
        #expect(
            facts.declarations[0].parameters.map { "\($0.typeNames.joined(separator: " ")) \($0.isWrapped)" } == [
                "T false", "T false", "Dictionary String T false", "Int T false", "Int true", "Sequence T false",
            ])
    }

    @Test func aFunctionOrSubscriptKeepsTheNamesItsResultTypeWrites() {
        let facts = FileFacts(
            parsing: """
                struct S {
                    func f() -> [Key: Value.Element] { [:] }
                    subscript(i: Int) -> Element? { nil }
                    func g() {}
                    init() {}
                }
                """)
        #expect(facts.declarations.map(\.resultTypeNames) == [[], ["Key", "Value"], ["Element"], [], [], []])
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

    /// Every parameter's usage in `Fixtures/ParameterUsage.swift` is what the compiler resolves: a parameter is used
    /// exactly when the index records a reference to it.
    @Test func aParameterIsUsedWhereTheCompilerRecordsAReferenceToIt() throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures").appendingPathComponent("ParameterUsage.swift")
        let source = try String(contentsOf: fixture, encoding: .utf8)
        let record = try indexRecord(compiling: source, includingLocals: true)
        var defined: [Position: [Int]] = [:]
        var referenced: Set<Int> = []
        for occurrence in record.occurrences {
            if occurrence.roles.contains(.definition), !occurrence.roles.contains(.implicit) {
                defined[Position(line: occurrence.line, column: occurrence.column), default: []].append(
                    occurrence.symbol)
            }
            if occurrence.roles.contains(.reference) {
                referenced.insert(occurrence.symbol)
            }
        }

        let parameters = FileFacts(parsing: source).declarations.flatMap(\.parameters).filter { $0.isUsed != nil }
        func described(_ parameter: Parameter, _ usage: String) -> String {
            "\(parameter.position.line):\(parameter.position.column) \(parameter.name ?? "-") \(usage)"
        }
        #expect(
            parameters.map { described($0, $0.isUsed == true ? "used" : "unused") }
                == parameters.map { parameter in
                    let symbols = defined[parameter.position, default: []]
                    guard symbols.count == 1 else {
                        return described(parameter, "defined by \(symbols.count) symbols")
                    }
                    return described(parameter, referenced.contains(symbols[0]) ? "used" : "unused")
                })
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
        Usage("func f(x: Int) { switch 1 {\n#if DEBUG\ncase 1: print(x)\n#endif\ndefault: break } }", used: true),
        Usage("func f(x: Int) { _ = [1]\n#if DEBUG\n.map { $0 + x }\n#endif\n}", used: true),
        // Uses after a construct whose names end with it.
        Usage("func f(x: Int, xs: [Int]) { for x in xs {}; print(x) }", used: true),
        Usage("func f(x: Int) { do {} catch let x { _ = x }; print(x) }", used: true),
        Usage("func f(error: Int) { do {} catch { _ = error }; print(error) }", used: true),
        Usage("func f(x: Int) { switch v { case let x: _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { switch v { case let x?: _ = x; case nil: print(x) } }", used: true),
        Usage("func f(x: Int) { if let x = other { _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { if c { let x = 1; _ = x } else { let x = 2; _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { guard c else { let x = 1; _ = x; return }; print(x) }", used: true),
        Usage("func f(x: Int) { while let x = next() { _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { _ = { x in x }; print(x) }", used: true),
        Usage("func f(x: Int) { _ = { let x = 1; _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { do { let x = 1; _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { defer { let x = 1; _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { func g(x: Int) { _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { func g() { let x = 1; _ = x }; print(x) }", used: true),
        Usage("func f(x: Int) { struct S { init(x: Int) {} }; print(x) }", used: true),
        Usage("func f(x: Int) { struct S { subscript(x: Int) -> Int { 0 } }; print(x) }", used: true),
        Usage("func f(x: Int) { var v: Int { get { 0 } set(x) {} }; print(x) }", used: true),
        Usage("func f(x: Int) { var v: Int { let x = 1; return x }; print(x) }", used: true),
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
        // Names in an `#if` condition, wherever the `#if` is.
        Usage("func f(DEBUG: Int) {\n#if DEBUG\n#endif\n}", used: false),
        Usage("func f(os: Int) { switch 1 {\n#if os(macOS)\ncase 1: break\n#endif\ndefault: break } }", used: false),
        Usage("func f(os: Int) { _ = [1]\n#if os(macOS)\n.count\n#endif\n}", used: false),
        Usage("func f(os: Int) {\n#if os(macOS)\n@inline(never)\n#endif\nfunc g() {}\n}", used: false),
        Usage("func f(os: Int) {\n#if os(macOS)\n@available(*, deprecated)\n#endif\nvar v = 0\n}", used: false),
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
