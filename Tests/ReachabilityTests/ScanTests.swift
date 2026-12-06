import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability
import ResourceReferences
import SourceFacts

/// Each fixture source marks the findings it expects with a trailing `// expect: <section>`, or `// expect debug:`,
/// `// expect release:`, `// expect left:` or `// expect right:` for a finding of one build's scan only, or
/// `// expect combined:` for one of the left and right builds' verdicts combined; a line can hold several. For a
/// declaration the section is `unused`, `tests-or-debug` or `undecided`, followed by its kind and quoted name, and the
/// finding is at the name;
/// for an unused parameter the marker is the finding's subject, `parameter 'name' of 'function(label:)'`, and the
/// finding is at the parameter's name; for an import it is `unused-import`, followed by `import of` and the quoted
/// module, and the finding is where the line's code starts; for a directive it is `superfluous-ignore`,
/// `unattached-directive` or `malformed-directive`, written in the directive's own comment and followed, for an
/// `ignore:parameters` name it finds, by `parameter` and the quoted name, and the finding is the comment. A declaration
/// without a marker is expected to be used, a parameter its body does not use exempt, and an import used or not judged.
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
        let expected = try markedFindings(path: path, contents: contents, label: build.rawValue)
        #expect(fixture.scans[build]!.findings.filter { $0.path == path } == expected)
    }

    @Test(arguments: FixtureScan.Build.allCases)
    func findingsAreInFixtureSourcesOnly(build: FixtureScan.Build) {
        let paths = Set(FixtureScan.sourcePaths(build) + FixtureScan.resourcePaths)
        #expect(fixture.scans[build]!.findings.filter { !paths.contains($0.path) } == [])
    }

    @Test(
        arguments: Set(FixtureScan.sourcePaths(.left) + FixtureScan.sourcePaths(.right)).sorted()
            + FixtureScan.resourcePaths)
    func combinedFindingsAreTheMarkedOnes(path: String) throws {
        let contents = try Data(contentsOf: FixtureScan.fixtures.appendingPathComponent(path))
        let expected = try markedFindings(path: path, contents: contents, label: "combined")
        #expect(try fixture.combined.findings.filter { $0.path == path } == expected)
    }

    @Test func combinedFindingsAreInFixtureSourcesOnly() throws {
        let paths = Set(
            FixtureScan.sourcePaths(.left) + FixtureScan.sourcePaths(.right) + FixtureScan.resourcePaths)
        #expect(try fixture.combined.findings.filter { !paths.contains($0.path) } == [])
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
                    section("Unused parameters", .unusedParameter),
                    section("Unused imports", .unusedImport),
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
        let excluded = fixture.scan.report(excluding: [
            try Glob("Library", in: tree), try Glob("**/Fakes.swift", in: tree),
        ])
        let kept = fixture.scan.findings.filter {
            !$0.path.hasPrefix("Library/") && $0.path != "TestSupport/Fakes.swift"
        }
        let excludedKinds = Set(fixture.scan.findings.filter { $0.path.hasPrefix("Library/") }.map(\.kind))
        #expect(excludedKinds.isSuperset(of: [.unused, .unreadableResource, .unresolvedClassName]))
        #expect(excluded.split(separator: "\n").count == kept.count + Finding.Kind.allCases.count)
        #expect(kept.allSatisfy { excluded.contains("\($0)\n") })
    }

    /// Every unused import the debug build's scan reports can be deleted, all at once, and every fixture module still
    /// compiles in each build.
    @Test func deletingEveryUnusedImportLeavesTheFixturesCompiling() throws {
        let unused = Dictionary(grouping: fixture.scan.findings.filter { $0.kind == .unusedImport }, by: \.path)
        #expect(!unused.isEmpty)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-imports-\(UUID().uuidString)", isDirectory: true)
        defer {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Issue.record(error, "could not remove the recompiled fixtures' directory")
            }
        }
        let root = directory.appendingPathComponent("sources")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: FixtureScan.fixtures, to: root)
        for (path, findings) in unused {
            let file = root.appendingPathComponent(path)
            var source = try String(contentsOf: file, encoding: .utf8)
            let starts = Set(
                findings.compactMap { finding -> Position? in
                    guard case .position(let line, let column) = finding.place else {
                        return nil
                    }
                    return Position(line: line, column: column)
                })
            let deleted = FileFacts(parsing: source).imports.filter { starts.contains($0.range.lowerBound) }
            #expect(deleted.count == findings.count, "\(path): an unused import is not where the scan reports it")
            for imported in deleted.reversed() {
                let range = imported.range
                source.removeSubrange(source.index(at: range.lowerBound)..<source.index(at: range.upperBound))
            }
            try source.write(to: file, atomically: true, encoding: .utf8)
        }
        try FixtureScan.compile(sourcesAt: root, in: directory, indexing: false)
    }

    @Test func aRootNoCompiledFileIsUnderIsAnError() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-empty-root-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let error = await #expect(throws: ScanError.self) {
            try await Verdicts(scanning: fixture.contents[.debug]!, tree: SourceTree(root: root.fileSystemPath))
        }
        #expect(error?.description.contains(root.fileSystemPath) == true)
        let compiled = Set(fixture.contents[.debug]!.units.compactMap(\.mainFile))
        #expect(compiled.contains { error?.description.contains($0) == true })
    }

    @Test func aTestModuleTheStoreDoesNotHoldIsAnError() async {
        await #expect(throws: ScanError.self) {
            try await Verdicts(
                scanning: fixture.contents[.debug]!, tree: SourceTree(root: fixture.root),
                testModules: ["NoSuchModule"])
        }
    }
}

/// The findings a fixture file's markers expect of the scan `label` names, sorted as a scan sorts them.
private func markedFindings(path: String, contents: Data, label: String) throws -> [Finding] {
    let source = String(decoding: contents, as: UTF8.self)
    var findings: [Finding] = []
    for (index, line) in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
        let location = "\(path):\(index + 1)"
        let markers = line.ranges(of: "// expect").filter { marker in
            (FixtureScan.Build.allCases.map(\.rawValue) + ["combined"]).map { " \($0):" }.contains {
                line[marker.upperBound...].hasPrefix($0)
            } || line[marker.upperBound...].hasPrefix(":")
        }
        for (offset, marker) in markers.enumerated() {
            let end = offset + 1 < markers.count ? markers[offset + 1].lowerBound : line.endIndex
            let text = line[marker.upperBound..<end]
            let colon = text.firstIndex(of: ":")!
            guard ["", " \(label)"].contains(text[..<colon]) else {
                continue
            }
            let marked = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            let words = marked.split(separator: " ", maxSplits: 1)
            let kind: Finding.Kind
            switch words.first {
            case "unused": kind = .unused
            case "tests-or-debug": kind = .usedOnlyByTestsOrDebugCode
            case "undecided": kind = .undecided
            case "parameter": kind = .unusedParameter
            case "superfluous-ignore": kind = .superfluousIgnore
            case "unattached-directive": kind = .unattachedDirective
            case "malformed-directive": kind = .malformedDirective
            case "unreadable-resource": kind = .unreadableResource
            case "unresolved-class-name": kind = .unresolvedClassName
            case "unused-import": kind = .unusedImport
            default:
                Issue.record("a marker with an unknown section at \(location)")
                continue
            }
            let declaration = line[..<markers[0].lowerBound]
            let subject: String
            let column: String.Index
            switch kind {
            case .unusedImport:
                subject = String(
                    try #require(words.last.flatMap { words.count == 2 ? $0 : nil }, "no subject at \(location)"))
                column = try #require(line.firstIndex { !$0.isWhitespace }, "no import at \(location)")
            case .unused, .usedOnlyByTestsOrDebugCode, .undecided:
                let named = try #require(
                    words.last.flatMap { words.count == 2 ? $0 : nil }, "no subject at \(location)")
                let quote = try #require(named.firstIndex(of: "'"), "a marker with no name at \(location)")
                // The store places a declaration at its name's first character.
                let baseName = named[quote...].dropFirst().prefix { $0 != "(" && $0 != "'" }
                column = try #require(declaration.range(of: baseName), "no \(baseName) at \(location)").lowerBound
                subject = String(named)
            case .unusedParameter:
                subject = marked
                let name = try #require(subject.split(separator: "'").dropFirst().first, "no name at \(location)")
                column = try #require(parameterName(name, in: declaration), "no \(name) at \(location)")
            case .superfluousIgnore, .unattachedDirective, .malformedDirective:
                column = try #require(line.range(of: "// swiffery:"), "no directive at \(location)").lowerBound
                subject = (words.count == 2 ? "\(words[1]) in " : "") + line[column...]
            case .unreadableResource:
                let format = try #require(ResourceFormat(fileName: path), "\(path) is no resource file")
                let error = try #require(throws: ResourceError.self) { try format.classReferences(in: contents) }
                findings.append(Finding(kind: kind, path: path, place: .line(index + 1), subject: error.message))
                continue
            case .unresolvedClassName:
                let name = try #require(words.count == 2 ? words.last : nil, "no class name at \(location)")
                findings.append(Finding(kind: kind, path: path, place: .line(index + 1), subject: String(name)))
                continue
            }
            findings.append(
                Finding(
                    kind: kind, path: path,
                    place: .position(line: index + 1, column: line.distance(from: line.startIndex, to: column) + 1),
                    subject: subject))
        }
    }
    return findings.sorted()
}

/// Where a parameter's name is written in `line`: the first `name` that starts a word and is followed by its `:`.
private func parameterName(_ name: Substring, in line: Substring) -> String.Index? {
    var start = line.startIndex
    while let found = line[start...].range(of: name) {
        let startsWord = found.lowerBound == line.startIndex
            || !line[line.index(before: found.lowerBound)].isIdentifierCharacter
        if startsWord, line[found.upperBound...].drop(while: \.isWhitespace).first == ":" {
            return found.lowerBound
        }
        start = found.upperBound
    }
    return nil
}

extension Character {
    fileprivate var isIdentifierCharacter: Bool {
        isLetter || isNumber || self == "_"
    }
}

extension String {
    /// Where a position the index store would give, a line and a UTF-8 column, is in the string.
    fileprivate func index(at position: Position) -> Index {
        // A checkout with Windows line endings ends a line with `\r\n`, which is one `Character`.
        var lineStart = utf8.startIndex
        for _ in 1..<position.line {
            lineStart = utf8.index(after: utf8[lineStart...].firstIndex(of: UInt8(ascii: "\n"))!)
        }
        return utf8.index(lineStart, offsetBy: position.column - 1)
    }
}
