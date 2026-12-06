import Testing

@testable import SourceFacts

struct ConditionalCompilationTests {
    @Test func eachDeclarationAndImportNamesTheInnermostClauseItIsWrittenIn() {
        let facts = FileFacts(
            parsing: """
                #if DEBUG
                func a() {}
                #elseif os(macOS) && !canImport(UIKit) || arch(arm64)
                import AppKit
                struct B {
                    #if swift(>=6)
                    func c() {}
                    #else
                    func d() {}
                    #endif
                }
                #else
                func e() {}
                #endif
                func f() {}
                """)
        let debug = Condition(text: "DEBUG", expression: .flag("DEBUG"))
        let platform = Condition(
            text: "os(macOS) && !canImport(UIKit) || arch(arm64)",
            expression: .any([
                .all([.call("os", arguments: ["macOS"]), .not(.call("canImport", arguments: ["UIKit"]))]),
                .call("arch", arguments: ["arm64"]),
            ]))
        let swift6 = Condition(text: "swift(>=6)", expression: .call("swift", arguments: [">=6"]))
        func range(_ startLine: Int, _ startColumn: Int, _ endLine: Int, _ endColumn: Int) -> Range<Position> {
            Position(line: startLine, column: startColumn)..<Position(line: endLine, column: endColumn)
        }
        #expect(
            facts.clauses == [
                Clause(
                    range: range(1, 1, 2, 12), parent: nil, block: 0, condition: debug, names: [],
                    holdsOnlyImports: false),
                Clause(
                    range: range(3, 1, 11, 2), parent: nil, block: 0, condition: platform, names: ["AppKit"],
                    holdsOnlyImports: false),
                Clause(
                    range: range(6, 5, 7, 16), parent: 1, block: 2, condition: swift6, names: [],
                    holdsOnlyImports: false),
                Clause(
                    range: range(8, 5, 9, 16), parent: 1, block: 2, condition: nil, names: [], holdsOnlyImports: false),
                Clause(
                    range: range(12, 1, 13, 12), parent: nil, block: 0, condition: nil, names: [],
                    holdsOnlyImports: false),
            ])
        func innermost(_ line: Int, _ column: Int) -> Int? {
            facts.innermostClause(containing: Position(line: line, column: column))
        }
        #expect(innermost(1, 1) == 0)
        #expect(innermost(2, 6) == 0)
        #expect(innermost(5, 8) == 1)
        #expect(innermost(7, 10) == 2)
        #expect(innermost(9, 10) == 3)
        #expect(innermost(11, 1) == 1)
        #expect(innermost(13, 6) == 4)
        #expect(innermost(14, 1) == nil)
        #expect(innermost(15, 6) == nil)
        #expect(
            facts.declarations.map { "\($0.name) \($0.clause.map(String.init) ?? "-")" } == [
                "a 0", "B 1", "c 2", "d 3", "e 4", "f -",
            ])
        #expect(facts.imports.map(\.clause) == [1])
    }

    /// Each case is code written inside nested `#if` blocks, innermost last, and whether a build without `DEBUG`
    /// leaves it out.
    static let nestedConditions: [([String], Bool)] = [
        (["DEBUG"], true),
        (["!DEBUG"], false),
        (["DEBUG && os(macOS)"], true),
        (["DEBUG || os(macOS)"], false),
        (["!(!DEBUG || TESTING)"], true),
        (["!(DEBUG || TESTING)"], false),
        (["(DEBUG)"], true),
        (["true && DEBUG"], true),
        (["false || DEBUG"], true),
        (["false"], true),
        (["DEBUG_TOOLS"], false),
        (["os(macOS)", "DEBUG"], true),
        (["DEBUG", "os(macOS)"], true),
        (["os(macOS)"], false),
    ]

    @Test(arguments: nestedConditions)
    func codeIsLeftOutWithoutAFlagWhenItsConditionsFailWithoutIt(_ conditions: [String], _ isLeftOut: Bool) throws {
        let source =
            conditions.map { "#if \($0)\n" }.joined() + "func f() {}\n"
            + String(repeating: "#endif\n", count: conditions.count)
        let facts = FileFacts(parsing: source)
        let clause = try #require(facts.declarations.first?.clause)
        #expect(facts.isLeftOut(without: "DEBUG", in: clause) == isLeftOut)
    }

    @Test func aClauseIsLeftOutWithoutAFlagWhenItsConditionOrOneBeforeItInItsBlockDecidesSo() {
        let facts = FileFacts(
            parsing: """
                #if DEBUG
                func debug() {}
                #else
                func notDebug() {}
                #endif
                #if !DEBUG
                func release() {}
                #elseif os(Linux)
                func linuxDebug() {}
                #else
                func otherDebug() {}
                #endif
                #if DEBUG
                func debugFirst() {}
                #elseif TESTING
                func testing() {}
                #else
                func neither() {}
                #endif
                #if os(Linux)
                func linux() {}
                #elseif DEBUG
                func debugAfterLinux() {}
                #endif
                #if true
                func always() {}
                #else
                func never() {}
                #endif
                #if DEBUG
                #if os(Linux)
                func nested() {}
                #else
                func nestedElse() {}
                #endif
                #endif
                func outside() {}
                """)
        #expect(
            facts.declarations.map { "\($0.name) \(facts.isLeftOut(without: "DEBUG", in: $0.clause))" } == [
                "debug true", "notDebug false", "release false", "linuxDebug true", "otherDebug true",
                "debugFirst true", "testing false", "neither false", "linux false", "debugAfterLinux true",
                "always false", "never true", "nested true", "nestedElse true", "outside false",
            ])
    }

    @Test func aClauseNamesWhatItsCodeMayReferTo() {
        let facts = FileFacts(
            parsing: #"""
                #if os(Linux)
                import Glibc
                func run(count: Int, _ values: [Int]) -> Int {
                    let total = helper(label: count) + values[0]
                    if let cached { return 1 }
                    for item in values where item > 0 { _ = item }
                    let make = Widget.init
                    _ = { (parameter: Int) in 0 }
                    _ = { shorthand in 0 }
                    _ = (\Model.items[0], $wrapped, $0)
                    return Self.compute(total) ?? `default`
                }
                struct Local<T>: Proto where T: Other { var stored: Kind }
                #if DEBUG
                nested()
                #endif
                #endif
                """#)
        #expect(
            facts.clauses.map(\.names) == [
                [
                    "Glibc", "Int", "helper", "count", "+", "values", "subscript", "cached", "item", ">", "Widget",
                    "init", "Model", "items", "wrapped", "Self", "compute", "total", "??", "default", "Proto", "T",
                    "Other", "Kind",
                ],
                ["nested"],
            ])
    }

    @Test func aClauseHoldsOnlyImportsWhenNothingButImportsAndBlocksOfThemIsWrittenInIt() {
        let facts = FileFacts(
            parsing: """
                #if canImport(Darwin)
                import Darwin
                #elseif canImport(Glibc)
                @preconcurrency import Glibc
                #if os(Linux)
                import Dispatch
                #endif
                #else
                // nothing
                #endif
                #if os(Linux)
                import Kit
                #if DEBUG
                import Kit
                #else
                run()
                #endif
                #endif
                #if os(Linux)
                import Kit
                func linux() {}
                #endif
                struct S {
                    #if os(Linux)
                    #else
                    func f() {}
                    #endif
                    @available(*, deprecated)
                    #if DEBUG
                    @objc
                    #endif
                    func g() {
                        switch 1 {
                        #if os(Linux)
                        case 1: break
                        #endif
                        default: break
                        }
                        _ = [1]
                        #if DEBUG
                        .count
                        #endif
                    }
                }
                """)
        #expect(
            facts.clauses.map { "\($0.range.lowerBound.line) \($0.holdsOnlyImports)" } == [
                "1 true", "3 true", "5 true", "8 true", "11 false", "13 true", "15 false", "19 false", "24 true",
                "25 false", "29 false", "34 false", "40 false",
            ])
    }

    @Test func anAttributeInsideAnIfNamesItsClause() {
        let facts = FileFacts(
            parsing: """
                #if compiler(>=6)
                @preconcurrency
                #else
                @MainActor
                #endif
                @objc func h() {}
                """)
        #expect(facts.declarations.map(\.clause) == [nil])
        #expect(
            facts.declarations[0].attributes.map { "\($0.name) \($0.clause.map(String.init) ?? "-")" } == [
                "preconcurrency 0", "MainActor 1", "objc -",
            ])
    }

    @Test(arguments: [
        ("DEBUG", Condition.Expression.flag("DEBUG")),
        ("true", .boolean(true)),
        ("false", .boolean(false)),
        ("(A)", .flag("A")),
        ("!(A || B)", .not(.any([.flag("A"), .flag("B")]))),
        ("A && B && C", .all([.flag("A"), .flag("B"), .flag("C")])),
        ("A || B && C || D", .any([.flag("A"), .all([.flag("B"), .flag("C")]), .flag("D")])),
        ("(A || B) && C", .all([.any([.flag("A"), .flag("B")]), .flag("C")])),
        ("canImport(Foo.Bar, _version: 2.1)", .call("canImport", arguments: ["Foo.Bar", "_version: 2.1"])),
        ("compiler(<6.2)", .call("compiler", arguments: ["<6.2"])),
        ("targetEnvironment(simulator)", .call("targetEnvironment", arguments: ["simulator"])),
        ("hasFeature(Embedded)", .call("hasFeature", arguments: ["Embedded"])),
        ("A == B", .unrecognized("A == B")),
        ("A + 1", .unrecognized("A + 1")),
    ])
    func aConditionIsParsedAsTheCompilerFoldsIt(_ written: String, _ expression: Condition.Expression) throws {
        let facts = FileFacts(parsing: "#if \(written)\n#endif\n")
        let condition = try #require(facts.clauses.first?.condition)
        #expect(condition == Condition(text: written, expression: expression))
    }

    @Test func aConditionsTextLeavesOutItsComments() {
        let facts = FileFacts(
            parsing: """
                #if A /* x */ && B // y
                #elseif os(/* x */macOS /* y */)
                #elseif A/* x */== B
                #endif
                """)
        #expect(
            facts.clauses.map(\.condition) == [
                Condition(text: "A && B", expression: .all([.flag("A"), .flag("B")])),
                Condition(text: "os(macOS)", expression: .call("os", arguments: ["macOS"])),
                Condition(text: "A== B", expression: .unrecognized("A== B")),
            ])
    }

    @Test func topLevelCodeIsAStatementAtFileScope() {
        #expect(
            !FileFacts(parsing: "import A\nlet x = 1\nfunc f() { print(x) }\nstruct S { var v = { g() }() }")
                .hasTopLevelCode)
        #expect(
            !FileFacts(parsing: "#warning(\"later\")\n#Preview { Text() }\n#if DEBUG\nfunc f() {}\n#endif")
                .hasTopLevelCode)
        #expect(FileFacts(parsing: "import A\nmain()").hasTopLevelCode)
        #expect(FileFacts(parsing: "if CommandLine.arguments.isEmpty { exit(1) }").hasTopLevelCode)
        #expect(FileFacts(parsing: "#if os(Linux)\nrun()\n#endif").hasTopLevelCode)
    }
}
