import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability

/// Each fixture source marks the findings it expects with a trailing `// expect: <section>`. For a declaration the
/// section is `unused` or `test-only`, followed by its kind and quoted name, and the finding is at the name; for a
/// directive it is `superfluous-ignore`, `unattached-directive` or `malformed-directive`, written in the directive's
/// own comment, and the finding is the comment. A declaration without a marker is expected to be used.
@Suite(.fixtureScan)
struct ScanTests {
    let fixture: FixtureScan

    init() throws {
        fixture = try #require(FixtureScan.current)
    }

    @Test(arguments: FixtureScan.sourcePaths)
    func findingsAreTheMarkedOnes(path: String) throws {
        let source = try String(contentsOf: FixtureScan.fixtures.appendingPathComponent(path), encoding: .utf8)
        let expected = try markedFindings(path: path, source: source)
        #expect(fixture.scan.findings.filter { $0.path == path } == expected)
    }

    @Test func findingsAreInFixtureSourcesOnly() {
        let paths = Set(FixtureScan.sourcePaths)
        #expect(fixture.scan.findings.filter { !paths.contains($0.path) } == [])
    }

    @Test func theReportListsEachKindsFindingsInASection() throws {
        let findings = fixture.scan.findings
        func section(_ title: String, _ kind: Finding.Kind) -> String {
            "\(title):\n" + findings.filter { $0.kind == kind }.map { "\($0)\n" }.joined()
        }
        #expect(
            fixture.scan.report()
                == [
                    section("Unused", .unused), section("Reached only by tests", .reachedOnlyByTests),
                    section("Superfluous ignores", .superfluousIgnore),
                    section("Unattached directives", .unattachedDirective),
                    section("Malformed directives", .malformedDirective),
                ].joined(separator: "\n"))
        let reset = try #require(findings.first { $0.subject == "instance method 'reset()'" })
        #expect(reset.description == "Library/References.swift:12:17: instance method 'reset()'")
    }

    @Test func excludingPathsRemovesTheirFindingsOnly() throws {
        let tree = try SourceTree(root: fixture.root)
        let excluded = try fixture.scan.report(excluding: [Glob("Library", in: tree), Glob("**/Fakes.swift", in: tree)])
        let kept = fixture.scan.findings.filter {
            !$0.path.hasPrefix("Library/") && $0.path != "TestSupport/Fakes.swift"
        }
        #expect(excluded.split(separator: "\n").count == kept.count + Finding.Kind.allCases.count)
        #expect(kept.allSatisfy { excluded.contains("\($0)\n") })
    }

    @Test func aRootNoCompiledFileIsUnderIsAnError() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-empty-root-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let error = await #expect(throws: ScanError.self) {
            try await Scan(store: fixture.contents, tree: SourceTree(root: root.fileSystemPath))
        }
        #expect(error?.description.contains(root.fileSystemPath) == true)
        let compiled = Set(fixture.contents.units.compactMap(\.mainFile))
        #expect(compiled.contains { error?.description.contains($0) == true })
    }

    @Test func aTestModuleTheStoreDoesNotHoldIsAnError() async {
        await #expect(throws: ScanError.self) {
            try await Scan(
                store: fixture.contents, tree: SourceTree(root: fixture.root), testModules: ["NoSuchModule"])
        }
    }
}

/// The findings a fixture source's markers expect, sorted as a scan sorts them.
private func markedFindings(path: String, source: String) throws -> [Finding] {
    var findings: [Finding] = []
    for (index, line) in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
        guard let marker = line.range(of: "// expect: ") else {
            continue
        }
        let location = "\(path):\(index + 1)"
        let words = line[marker.upperBound...].split(separator: " ", maxSplits: 1)
        let kind: Finding.Kind
        switch words.first {
        case "unused": kind = .unused
        case "test-only": kind = .reachedOnlyByTests
        case "superfluous-ignore": kind = .superfluousIgnore
        case "unattached-directive": kind = .unattachedDirective
        case "malformed-directive": kind = .malformedDirective
        default:
            Issue.record("a marker with an unknown section at \(location)")
            continue
        }
        let subject: Substring
        let column: String.Index
        if [.unused, .reachedOnlyByTests].contains(kind) {
            subject = try #require(words.last.flatMap { words.count == 2 ? $0 : nil }, "no subject at \(location)")
            let quote = try #require(subject.firstIndex(of: "'"), "a marker with no name at \(location)")
            // The store places a declaration at its name's first character.
            let baseName = subject[quote...].dropFirst().prefix { $0 != "(" && $0 != "'" }
            column = try #require(line[..<marker.lowerBound].range(of: baseName), "no \(baseName) at \(location)")
                .lowerBound
        } else {
            column = try #require(line.range(of: "// swiffery:"), "no directive at \(location)").lowerBound
            subject = line[column...]
        }
        findings.append(
            Finding(
                kind: kind, path: path, line: index + 1, column: line.distance(from: line.startIndex, to: column) + 1,
                subject: String(subject)))
    }
    return findings.sorted()
}
