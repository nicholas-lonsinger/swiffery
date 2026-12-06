import Testing

@testable import SourceFacts

struct DirectiveTests {
    @Test(arguments: [
        // Before a declaration; trailing the line it ends on, else a line from its first token through its name.
        Placement("// swiffery:ignore\nfunc a() {}", .declarations([0])),
        Placement("// swiffery:ignore\n\nfunc a() {}", .declarations([0])),
        Placement("func a() { // swiffery:ignore\n}", .declarations([0])),
        Placement("func a() {} // swiffery:ignore", .declarations([0])),
        Placement("@objc\n// swiffery:ignore\nfunc a() {}", .declarations([0])),
        Placement("@objc // swiffery:ignore\nfunc a() {}", .declarations([0])),
        Placement("@objc\nfunc a() { // swiffery:ignore\n}", .declarations([0])),
        Placement("struct S {\n    // swiffery:ignore\n    func a() {}\n}", .declarations([1])),
        Placement("struct S { // swiffery:ignore\n    func a() {}\n}", .declarations([0])),
        Placement("struct S { func a() {} } // swiffery:ignore", .declarations([0])),
        Placement("extension E { func a() {} // swiffery:ignore\n    func b() {}\n}", .declarations([1])),
        Placement("func a() {}; func b() {} // swiffery:ignore", .declarations([1])),
        Placement("func a() {}; // swiffery:ignore", .declarations([0])),
        Placement("func a() {\n}; func b() { // swiffery:ignore\n}", .declarations([0])),
        Placement("struct S { func a() { // swiffery:ignore\n}\n}", .declarations([0])),
        Placement("var x: Int { // swiffery:ignore\n    0\n}", .declarations([0])),
        Placement("var x: Int {\n    get { 0 } // swiffery:ignore\n}", .declarations([1])),
        Placement("// swiffery:ignore\nvar a = 1, b = 2", .declarations([0, 1])),
        Placement("enum E {\n    case x, y // swiffery:ignore\n}", .declarations([1, 2])),
        Placement("func f() {\n    // swiffery:ignore\n    let local = 1\n}", .declarations([1])),
        Placement("// swiffery:ignore\nimport Foundation", .import(0)),
        Placement("import Foundation // swiffery:ignore", .import(0)),
        // Where nothing takes it.
        Placement("func f() {\n    // swiffery:ignore\n    print(1)\n}", .unattached),
        Placement("func f(\n    a: Int // swiffery:ignore\n) {}", .unattached),
        Placement("// swiffery:ignore\n#if DEBUG\nfunc f() {}\n#endif", .unattached),
        Placement("struct S {\n    func a() {}\n    // swiffery:ignore\n}", .unattached),
        Placement("func a() {}\n// swiffery:ignore", .unattached),
        // The whole file, from its first comment only.
        Placement("// swiffery:ignore:all\nfunc a() {}", .file),
        Placement("func a() {} // swiffery:ignore:all", .file),
        Placement("// Copyright\n// swiffery:ignore:all\nfunc a() {}", .unattached),
        Placement("/* header */\n// swiffery:ignore:all\nfunc a() {}", .unattached),
        Placement("/// Docs.\n// swiffery:ignore:all\nfunc a() {}", .unattached),
        // Parameters.
        Placement("// swiffery:ignore:parameters a, b\nfunc f(a: Int, b: Int) {}", .parameters(["a", "b"], of: [0])),
        Placement("func f(a: Int, b: Int) {} // swiffery:ignore:parameters a,b", .parameters(["a", "b"], of: [0])),
        Placement("// swiffery:ignore:parameters b\nfunc f(a b: Int) {}", .parameters(["b"], of: [0])),
        Placement(
            "enum E {\n    case a(x: Int), b(x: Int, y: Int) // swiffery:ignore:parameters x\n}",
            .parameters(["x"], of: [1, 2])),
        Placement(
            "enum E {\n    case a(x: Int), b(x: Int, y: Int) // swiffery:ignore:parameters y\n}",
            .missingParameters(["y"])),
        Placement("// swiffery:ignore:parameters a, c\nfunc f(a: Int, b: Int) {}", .missingParameters(["c"])),
        Placement("// swiffery:ignore:parameters a\nfunc f(a _: Int) {}", .missingParameters(["a"])),
        Placement("// swiffery:ignore:parameters a\nstruct S {}", .missingParameters(["a"])),
        Placement("// swiffery:ignore:parameters a\nimport A", .missingParameters(["a"])),
        Placement("func f() {\n    // swiffery:ignore:parameters a\n    print(1)\n}", .unattached),
        // Malformed.
        Placement("// swiffery:ignore:parameters\nfunc f(a: Int) {}", .malformed),
        Placement("// swiffery:ignore:parameters a,\nfunc f(a: Int) {}", .malformed),
        Placement("// swiffery:ignore:parameters a b\nfunc f(a: Int) {}", .malformed),
        Placement("// swiffery:ignored\nfunc a() {}", .malformed),
        Placement("// swiffery:ignore:everything\nfunc a() {}", .malformed),
        Placement("// swiffery: ignore\nfunc a() {}", .malformed),
        Placement("// swiffery:\nfunc a() {}", .malformed),
    ])
    func aDirectiveTakesTheDeclarationItIsWrittenOn(_ placement: Placement) {
        #expect(FileFacts(parsing: placement.source).directives.map(\.effect) == [placement.effect])
    }

    @Test func otherCommentsAreNoDirectives() {
        let facts = FileFacts(
            parsing: """
                //swiffery:ignore
                /// swiffery:ignore
                /* swiffery:ignore */
                /** swiffery:ignore */
                // Swiffery:ignore
                // See swiffery:ignore.
                func a() {}
                """)
        #expect(facts.directives.isEmpty)
    }

    @Test func aDirectiveKeepsItsPositionTextAndReason() {
        let facts = FileFacts(
            parsing: """
                // swiffery:ignore:all - generated
                /* é */ func a() {} // swiffery:ignore - kept for the ABI
                func b() {} // swiffery:ignore -
                """)
        #expect(
            facts.directives == [
                Directive(
                    position: Position(line: 1, column: 1), text: "// swiffery:ignore:all - generated",
                    reason: "generated", effect: .file),
                Directive(
                    position: Position(line: 2, column: 22), text: "// swiffery:ignore - kept for the ABI",
                    reason: "kept for the ABI", effect: .declarations([0])),
                Directive(
                    position: Position(line: 3, column: 13), text: "// swiffery:ignore -", reason: nil,
                    effect: .malformed),
            ])
    }
}

struct Placement: Sendable, CustomTestStringConvertible {
    let source: String
    let effect: Directive.Effect

    init(_ source: String, _ effect: Directive.Effect) {
        self.source = source
        self.effect = effect
    }

    var testDescription: String { source }
}
