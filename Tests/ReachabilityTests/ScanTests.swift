import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability
import ResourceReferences

/// Each fixture source marks the findings it expects with a trailing `// expect: <section>`, or `// expect debug:` or
/// `// expect release:` for a finding of one build's scan only; a line can hold one of each. For a declaration the
/// section is `unused`, `tests-or-debug` or `undecided`, followed by its kind and quoted name, and the finding is at
/// the name; for a directive it is `superfluous-ignore`, `unattached-directive` or `malformed-directive`, written in
/// the directive's own comment, and the finding is the comment. A declaration without a marker is expected to be used.
///
/// A resource file in a format with `//` comments marks a line its reader rejects with `// expect:
/// unreadable-resource`, the finding's subject being the reader's message, and a class name no declaration can be
/// matched to with `// expect: unresolved-class-name` and the name as written.
@Suite(.fixtureScan)
struct ScanTests {
    let fixture: FixtureScan

    init() throws {
        fixture = try #require(FixtureScan.current)
    }

    @Test(
        arguments: FixtureScan.Build.allCases.flatMap { build in
            (FixtureScan.sourcePaths(build) + FixtureScan.resourcePaths).map { (build, $0) }
        })
    func findingsAreTheMarkedOnes(build: FixtureScan.Build, path: String) throws {
        let contents = try Data(contentsOf: FixtureScan.fixtures.appendingPathComponent(path))
        let expected = try markedFindings(path: path, contents: contents, build: build)
        #expect(fixture.scans[build]!.findings.filter { $0.path == path } == expected)
    }

    @Test(arguments: FixtureScan.Build.allCases)
    func findingsAreInFixtureSourcesOnly(build: FixtureScan.Build) {
        let paths = Set(FixtureScan.sourcePaths(build) + FixtureScan.resourcePaths)
        #expect(fixture.scans[build]!.findings.filter { !paths.contains($0.path) } == [])
    }

    @Test func theReportListsEachKindsFindingsInASection() throws {
        let findings = fixture.scan.findings
        func section(_ title: String, _ kind: Finding.Kind) -> String {
            "\(title):\n" + findings.filter { $0.kind == kind }.map { "\($0)\n" }.joined()
        }
        #expect(
            fixture.scan.report()
                == [
                    section("Unused", .unused),
                    section("Used only by tests or debug-only code", .usedOnlyByTestsOrDebugCode),
                    section("Undecided, as code this build did not compile may use them", .undecided),
                    section("Superfluous ignores", .superfluousIgnore),
                    section("Unattached directives", .unattachedDirective),
                    section("Malformed directives", .malformedDirective),
                    section("Unreadable resource files", .unreadableResource),
                    section("Unresolved class names in resource files", .unresolvedClassName),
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
        let excludedKinds = Set(fixture.scan.findings.filter { $0.path.hasPrefix("Library/") }.map(\.kind))
        #expect(excludedKinds.isSuperset(of: [.unused, .unreadableResource, .unresolvedClassName]))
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

/// The findings a fixture file's markers expect of a build's scan, sorted as a scan sorts them.
private func markedFindings(path: String, contents: Data, build: FixtureScan.Build) throws -> [Finding] {
    let source = String(decoding: contents, as: UTF8.self)
    var findings: [Finding] = []
    for (index, line) in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
        let location = "\(path):\(index + 1)"
        let markers = line.ranges(of: "// expect").filter { marker in
            [":", " debug:", " release:"].contains { line[marker.upperBound...].hasPrefix($0) }
        }
        for (offset, marker) in markers.enumerated() {
            let end = offset + 1 < markers.count ? markers[offset + 1].lowerBound : line.endIndex
            let text = line[marker.upperBound..<end]
            let colon = text.firstIndex(of: ":")!
            guard ["", " \(build.rawValue)"].contains(text[..<colon]) else {
                continue
            }
            let words = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                .split(separator: " ", maxSplits: 1)
            let kind: Finding.Kind
            switch words.first {
            case "unused": kind = .unused
            case "tests-or-debug": kind = .usedOnlyByTestsOrDebugCode
            case "undecided": kind = .undecided
            case "superfluous-ignore": kind = .superfluousIgnore
            case "unattached-directive": kind = .unattachedDirective
            case "malformed-directive": kind = .malformedDirective
            case "unreadable-resource": kind = .unreadableResource
            case "unresolved-class-name": kind = .unresolvedClassName
            default:
                Issue.record("a marker with an unknown section at \(location)")
                continue
            }
            if kind == .unreadableResource {
                let format = try #require(ResourceFormat(fileName: path), "\(path) is no resource file")
                let error = try #require(throws: ResourceError.self) { try format.classReferences(in: contents) }
                findings.append(Finding(kind: kind, path: path, place: .line(index + 1), subject: error.message))
                continue
            }
            if kind == .unresolvedClassName {
                let name = try #require(words.count == 2 ? words.last : nil, "no class name at \(location)")
                findings.append(Finding(kind: kind, path: path, place: .line(index + 1), subject: String(name)))
                continue
            }
            let subject: Substring
            let column: String.Index
            if [.unused, .usedOnlyByTestsOrDebugCode, .undecided].contains(kind) {
                subject = try #require(words.last.flatMap { words.count == 2 ? $0 : nil }, "no subject at \(location)")
                let quote = try #require(subject.firstIndex(of: "'"), "a marker with no name at \(location)")
                // The store places a declaration at its name's first character.
                let baseName = subject[quote...].dropFirst().prefix { $0 != "(" && $0 != "'" }
                let declaration = line[..<markers[0].lowerBound]
                column = try #require(declaration.range(of: baseName), "no \(baseName) at \(location)").lowerBound
            } else {
                column = try #require(line.range(of: "// swiffery:"), "no directive at \(location)").lowerBound
                subject = line[column...]
            }
            findings.append(
                Finding(
                    kind: kind, path: path,
                    place: .position(line: index + 1, column: line.distance(from: line.startIndex, to: column) + 1),
                    subject: String(subject)))
        }
    }
    return findings.sorted()
}
