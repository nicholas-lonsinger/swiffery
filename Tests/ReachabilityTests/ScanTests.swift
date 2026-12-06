import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability

/// Each fixture source marks the findings it expects with a trailing `// expect: <section> <kind> '<name>'`, where the
/// section is `unused` or `test-only`. A declaration without a marker is expected to be used.
@Suite(.fixtureScan)
struct ScanTests {
    let fixture: FixtureScan

    init() throws {
        fixture = try #require(FixtureScan.current)
    }

    @Test(arguments: FixtureScan.sourcePaths)
    func findingsAreTheMarkedDeclarations(path: String) throws {
        let source = try String(contentsOf: FixtureScan.fixtures.appendingPathComponent(path), encoding: .utf8)
        let expected = try Markers(path: path, source: source)
        #expect(fixture.scan.unused.filter { $0.path == path } == expected.unused)
        #expect(fixture.scan.reachedOnlyByTests.filter { $0.path == path } == expected.reachedOnlyByTests)
    }

    @Test func findingsAreInFixtureSourcesOnly() {
        let paths = Set(FixtureScan.sourcePaths)
        #expect((fixture.scan.unused + fixture.scan.reachedOnlyByTests).filter { !paths.contains($0.path) } == [])
    }

    @Test func theReportListsEachSectionsFindings() throws {
        let scan = fixture.scan
        let report = scan.report()
        #expect(
            report
                == "Unused:\n" + scan.unused.map { "\($0)\n" }.joined() + "\nReached only by tests:\n"
                + scan.reachedOnlyByTests.map { "\($0)\n" }.joined())
        let reset = try #require(scan.unused.first { $0.name == "reset()" })
        #expect(reset.description == "Library/References.swift:12:17: instance method 'reset()'")
    }

    @Test func excludingPathsRemovesTheirFindingsOnly() throws {
        let tree = try SourceTree(root: fixture.root)
        let excluded = fixture.scan.report(excluding: [try Glob("Library", in: tree), try Glob("**/Fakes.swift", in: tree)])
        let kept = (fixture.scan.unused + fixture.scan.reachedOnlyByTests).filter {
            !$0.path.hasPrefix("Library/") && $0.path != "TestSupport/Fakes.swift"
        }
        #expect(excluded.split(separator: "\n").count == kept.count + 2)
        #expect(kept.allSatisfy { excluded.contains("\($0)\n") })
    }

    @Test func aRootNoCompiledFileIsUnderIsAnError() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-empty-root-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let error = try #require(throws: ScanError.self) {
            try Scan(store: fixture.contents, tree: SourceTree(root: root.fileSystemPath))
        }
        #expect(error.description.contains(root.fileSystemPath))
        let compiled = Set(fixture.contents.units.compactMap(\.mainFile))
        #expect(compiled.contains { error.description.contains($0) })
    }

    @Test func aTestModuleTheStoreDoesNotHoldIsAnError() {
        #expect(throws: ScanError.self) {
            try Scan(
                store: fixture.contents, tree: SourceTree(root: fixture.root), testModules: ["NoSuchModule"])
        }
    }
}

/// The findings a fixture source's markers expect.
private struct Markers {
    private(set) var unused: [Finding] = []
    private(set) var reachedOnlyByTests: [Finding] = []

    init(path: String, source: String) throws {
        for (index, line) in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            guard let marker = line.range(of: "// expect: ") else {
                continue
            }
            let code = line[..<marker.lowerBound]
            let words = line[marker.upperBound...].split(separator: " ", maxSplits: 1)
            let description = try #require(words.last, "a marker with no kind or name at \(path):\(index + 1)")
            let quote = try #require(description.firstIndex(of: "'"), "a marker with no name at \(path):\(index + 1)")
            let name = String(description[quote...].dropFirst().dropLast())
            // The store places a declaration at its name's first character.
            let baseName = name.prefix { $0 != "(" }
            let column = try #require(code.range(of: baseName), "no \(baseName) at \(path):\(index + 1)")
            let finding = Finding(
                path: path, line: index + 1, column: code.distance(from: code.startIndex, to: column.lowerBound) + 1,
                kind: String(description[..<quote].dropLast()), name: name)
            switch words.first {
            case "unused": unused.append(finding)
            case "test-only": reachedOnlyByTests.append(finding)
            default: Issue.record("a marker with an unknown section at \(path):\(index + 1)")
            }
        }
    }
}
