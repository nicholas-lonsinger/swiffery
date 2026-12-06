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
        #expect(
            facts.clauses == [
                Clause(position: Position(line: 1, column: 1), parent: nil, condition: debug, excluded: []),
                Clause(position: Position(line: 3, column: 1), parent: nil, condition: platform, excluded: [debug]),
                Clause(position: Position(line: 6, column: 5), parent: 1, condition: swift6, excluded: []),
                Clause(position: Position(line: 8, column: 5), parent: 1, condition: nil, excluded: [swift6]),
                Clause(
                    position: Position(line: 12, column: 1), parent: nil, condition: nil, excluded: [debug, platform]),
            ])
        #expect(
            facts.declarations.map { "\($0.name) \($0.clause.map(String.init) ?? "-")" } == [
                "a 0", "B 1", "c 2", "d 3", "e 4", "f -",
            ])
        #expect(facts.imports.map(\.clause) == [1])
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
