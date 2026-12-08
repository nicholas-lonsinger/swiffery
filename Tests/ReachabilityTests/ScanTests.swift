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
/// module, and the finding is where the line's code starts; for code that leaves its file's imports unjudged it is
/// `unjudged`, followed by the finding's subject, and the finding is where `unjudgedCode(_:in:)` finds that code; for a
/// `public` or `open` nothing needs it is `redundant-public`, followed by the finding's subject, the keyword then the
/// declaration's kind and quoted name, and the finding is at the line's first such keyword; for a directive it is
/// `superfluous-ignore`, `unattached-directive` or `malformed-directive`, written in the directive's own comment and
/// followed, for an `ignore:parameters` name it finds, by `parameter` and the quoted name, and the finding is the
/// comment. A declaration without a marker is expected to be used, a parameter its body does not use exempt, an import
/// used or not judged, no code to leave its file's imports unjudged, and a `public` or `open` needed or not judged.
///
/// A resource file in a format with `//` comments marks a line its reader rejects with `// expect:
/// unreadable-resource`, the finding's subject being the reader's message, and a class name no declaration can be
/// matched to with `// expect: unresolved-class-name` and the name as written.
///
/// A scan lists each Swift file of the fixtures its build did not compile but those `neverListed` holds, and the
/// combined report each that neither the left nor the right build compiled.
@Suite(.fixtureScan)
struct ScanTests {
    let fixture: FixtureScan

    /// The Swift files of the fixtures no scan lists, whatever its build compiled: those under a directory of build
    /// output, the manifests and the scripts. `Uncompiled/Stale.swift`, in no module, `Uncompiled/PackageInfo.swift`
    /// and `Uncompiled/NotAScript.swift` are listed by every scan.
    private static let neverListed: Set<String> = [
        "DerivedSources.noindex/Generated.swift", "SourcePackages/checkouts/Dependency/Dependency.swift",
        "SourcePackages/checkouts/Outside/Outside.swift", "Uncompiled/ByteOrderMarkScript.swift",
        "Uncompiled/Package.swift", "Uncompiled/Package@swift-6.0.swift", "Uncompiled/script.swift",
    ]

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

    /// What a scan finds outside the sources its build compiled, and every file it lists, are the Swift files it did
    /// not compile.
    @Test(arguments: FixtureScan.Build.allCases)
    func aScanListsTheSwiftFilesItsBuildDidNotCompileAndNothingElseOutsideItsSources(build: FixtureScan.Build) {
        let paths = Set(FixtureScan.sourcePaths(build) + FixtureScan.resourcePaths)
        let findings = fixture.scans[build]!.findings
        #expect(findings.filter { !paths.contains($0.path) || $0.kind == .uncompiledFile } == uncompiledFiles([build]))
    }

    @Test(
        arguments: Set(FixtureScan.sourcePaths(.left) + FixtureScan.sourcePaths(.right)).sorted()
            + FixtureScan.resourcePaths)
    func combinedFindingsAreTheMarkedOnes(path: String) throws {
        let contents = try Data(contentsOf: FixtureScan.fixtures.appendingPathComponent(path))
        let expected = try markedFindings(path: path, contents: contents, label: "combined")
        let findings = try fixture.combined.findings.filter { $0.path == path }
        #expect(findings == expected)
    }

    @Test func theCombinedReportListsTheSwiftFilesNeitherBuildCompiledAndNothingElseOutsideTheirSources() throws {
        let paths = Set(
            FixtureScan.sourcePaths(.left) + FixtureScan.sourcePaths(.right) + FixtureScan.resourcePaths)
        let findings = try fixture.combined.findings
        #expect(
            findings.filter { !paths.contains($0.path) || $0.kind == .uncompiledFile }
                == uncompiledFiles([.left, .right]))
    }

    /// What a report of `builds` lists of the Swift files of the fixtures: each that none of them compiled.
    private func uncompiledFiles(_ builds: [FixtureScan.Build]) -> [Finding] {
        let compiled = Set(builds.flatMap(FixtureScan.sourcePaths))
        return FixtureScan.swiftPaths.filter { !compiled.contains($0) && !Self.neverListed.contains($0) }.map {
            Finding(kind: .uncompiledFile, path: $0, place: .file, subject: "Swift file")
        }
    }

    @Test func theReportListsEachKindsFindingsInASection() throws {
        let findings = fixture.scan.findings
        func section(_ title: String, _ kind: Finding.Kind) -> String {
            "\(title):\n" + findings.filter { $0.kind == kind }.map { "\($0)\n" }.joined()
        }
        #expect(
            try fixture.scan.report().description
                == [
                    section("Unused", .unused),
                    section("Used only by tests or debug-only code", .usedOnlyByTestsOrDebugCode),
                    section("Undecided, as code this build did not compile may use them", .undecided),
                    section("Swift files this build did not compile", .uncompiledFile),
                    section("Unused parameters", .unusedParameter),
                    section("Unused imports", .unusedImport),
                    section("Code that leaves its file's imports unjudged", .unjudgedImports),
                    section("Redundant public and open", .redundantPublic),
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
        let excluded = try fixture.scan.report(excluding: [
            try Glob("Library", in: tree), try Glob("**/Fakes.swift", in: tree), try Glob("**/Stale.swift", in: tree),
            try Glob("**/UnjudgedShorthand.swift", in: tree),
        ]).description
        let excludedFiles = [
            "TestSupport/Fakes.swift", "Uncompiled/Stale.swift", "MemberVisibilityReader/UnjudgedShorthand.swift",
        ]
        let kept = fixture.scan.findings.filter { !$0.path.hasPrefix("Library/") && !excludedFiles.contains($0.path) }
        let excludedKinds = Set(fixture.scan.findings.filter { !kept.contains($0) }.map(\.kind))
        #expect(
            excludedKinds.isSuperset(of: [
                .unused, .uncompiledFile, .unjudgedImports, .unreadableResource, .unresolvedClassName,
            ]))
        #expect(excluded.split(separator: "\n").count == kept.count + Finding.Kind.allCases.count)
        #expect(kept.allSatisfy { excluded.contains("\($0)\n") })
    }

    /// A file that lists code that leaves its imports unjudged, with what the line asks for, and the file where that is
    /// done: the same file with the line's type or import written, which the same build's scan judges, or the same
    /// file in the combined report of builds one of which compiles the clause the line lists.
    struct ListedFix: Sendable, CustomTestStringConvertible {
        let listed: String
        let build: FixtureScan.Build
        let fixed: String
        /// The build whose scan judges `fixed`; `nil` for the left and right builds' combined report.
        let fixedBuild: FixtureScan.Build?

        var testDescription: String {
            fixed == listed ? "\(listed), combined" : fixed
        }

        static let all: [ListedFix] = {
            var fixes = [
                ListedFix(
                    listed: "MemberVisibilityReader/UnjudgedShorthand.swift", build: .debug,
                    fixed: "MemberVisibilityReader/JudgedShorthand.swift", fixedBuild: .debug),
                ListedFix(
                    listed: "MemberVisibilityReader/UnjudgedGenericResult.swift", build: .debug,
                    fixed: "MemberVisibilityReader/JudgedGenericResult.swift", fixedBuild: .debug),
                ListedFix(
                    listed: "PortableTool/LeftShorthand.swift", build: .left, fixed: "PortableTool/LeftTyped.swift",
                    fixedBuild: .left),
                ListedFix(
                    listed: "PortableTool/LeftTyped.swift", build: .right, fixed: "PortableTool/LeftTyped.swift",
                    fixedBuild: nil),
            ]
            #if canImport(Darwin)
            fixes.append(
                ListedFix(
                    listed: "OverlayDirectReader/Overlay.swift", build: .debug,
                    fixed: "OverlayDirectReader/OverlayImported.swift", fixedBuild: .debug))
            #endif
            return fixes
        }()
    }

    /// Doing what a listed line asks for lets the scan judge the file's imports: the line asks for something, and where
    /// it is done the file lists nothing that leaves them unjudged and an import is reported; the file it is done in
    /// differs from the listed one only in one line of code.
    @Test(arguments: ListedFix.all)
    func doingWhatAListedLineAsksForLetsTheScanJudgeItsFile(fix: ListedFix) throws {
        let listed = fixture.scans[fix.build]!.findings.filter { $0.path == fix.listed && $0.kind == .unjudgedImports }
        #expect(listed.count == 1)
        #expect(listed.allSatisfy { $0.subject.contains(", until ") })
        let fixed = try (fix.fixedBuild.map { fixture.scans[$0]!.findings } ?? fixture.combined.findings).filter {
            $0.path == fix.fixed
        }
        #expect(!fixed.contains { $0.kind == .unjudgedImports })
        #expect(fixed.contains { $0.kind == .unusedImport })
        guard fix.fixed != fix.listed else {
            return
        }
        let (before, after) = (try code(of: fix.listed), try code(of: fix.fixed))
        let kept = zip(before, after).prefix { $0 == $1 }.count
        let keptAfter = zip(before.dropFirst(kept).reversed(), after.dropFirst(kept).reversed()).prefix { $0 == $1 }
            .count
        #expect(before.count - kept - keptAfter <= 1 && after.count - kept - keptAfter == 1)
    }

    /// The lines of a fixture file that hold code, without their comments and the spaces around it.
    private func code(of path: String) throws -> [String] {
        let source = try String(contentsOf: FixtureScan.fixtures.appendingPathComponent(path), encoding: .utf8)
        return source.split(whereSeparator: \.isNewline).compactMap { line in
            let code = (line.range(of: "//").map { line[..<$0.lowerBound] } ?? line).trimmingCharacters(
                in: .whitespaces)
            return code.isEmpty ? nil : code
        }
    }

    /// What a build's scan reports can be done, all at once, and every fixture module of the build still compiles with
    /// no warning it did not give before: every unused import deleted, and every `public` or `open` nothing needs
    /// written `internal`, or deleted where it is written on an extension.
    @Test(arguments: FixtureScan.Build.allCases)
    func doingWhatTheScanReportsLeavesItsBuildCompiling(build: FixtureScan.Build) async throws {
        let edited = fixture.scans[build]!.findings.filter { [.unusedImport, .redundantPublic].contains($0.kind) }
        if build == .debug {
            #expect(Set(edited.map(\.kind)) == [.unusedImport, .redundantPublic])
        }
        try await expectCompiling(builds: [build], with: try await importsAndKeywordsEdited(by: edited))
    }

    /// What the left and the right builds' combined report lists can be done, all at once, and every fixture module of
    /// every build still compiles with no warning it did not give before, code only one of the two compiles included.
    @Test func doingWhatTheCombinedReportListsLeavesEveryBuildCompiling() async throws {
        let edited = try fixture.combined.findings.filter { [.unusedImport, .redundantPublic].contains($0.kind) }
        #expect(Set(edited.map(\.kind)) == [.unusedImport, .redundantPublic])
        try await expectCompiling(
            builds: FixtureScan.Build.allCases, with: try await importsAndKeywordsEdited(by: edited))
    }

    /// What a report lists as unused can be deleted, all at once, and every fixture module of each build it reports on
    /// still compiles with no warning it did not give before — the twins build's own report, and the left and the
    /// right builds' combined: each declaration whole, with what is written inside it, and each extension that it
    /// leaves holding no member and whose type or a protocol it declares, where a build's store defines them, is
    /// deleted.
    @Test(arguments: [[FixtureScan.Build.twins], [.left, .right]])
    func deletingWhatAReportListsUnusedLeavesItsBuildsCompiling(builds: [FixtureScan.Build]) async throws {
        let report = try builds.dropFirst().reduce(fixture.scans[builds[0]]!) {
            try $0.combined(with: fixture.scans[$1]!)
        }
        let unused = report.findings.filter { $0.kind == .unused }
        let facts = try await Self.facts(of: Set(unused.map(\.path)).union(builds.flatMap(FixtureScan.sourcePaths)))
        var deleted: [String: [Range<Position>]] = [:]
        var deletedPlaces = Set<PathPosition>()
        for finding in unused {
            guard case .position(let line, let column) = finding.place else {
                Issue.record("\(finding) is at no position")
                continue
            }
            let place = Position(line: line, column: column)
            let declaration = try #require(
                facts[finding.path]!.declarations.first { $0.namePosition == place }, "\(finding) names no declaration")
            deleted[finding.path, default: []].append(declaration.range)
            deletedPlaces.insert(PathPosition(path: finding.path, place))
        }
        // Where each extension a build compiled is, and where the declarations its header names are.
        var namedByExtension: [PathPosition: Set<PathPosition>] = [:]
        let tree = try SourceTree(root: fixture.root)
        for build in builds {
            let model = try StoreModel(store: fixture.contents[build]!, tree: tree)
            func places(_ symbol: SymbolID) -> [PathPosition] {
                model.symbols[symbol].definitions.filter { !$0.isImplicit }.map { definition in
                    PathPosition(path: model.files[definition.file].path, definition.location.position)
                }
            }
            for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && symbol.info.kind == .extension {
                let named = ([symbol.extendedType].compactMap(\.self) + symbol.supertypes).flatMap(places)
                for place in places(id) {
                    namedByExtension[place, default: []].formUnion(named)
                }
            }
        }
        for (path, facts) in facts {
            for (index, declaration) in facts.declarations.enumerated() where declaration.kind == .extension {
                let isEmptied = facts.declarations.allSatisfy { member in
                    member.parent != index
                        || deleted[path, default: []].contains { $0.contains(member.range.lowerBound) }
                }
                let named = namedByExtension[PathPosition(path: path, declaration.namePosition), default: []]
                if isEmptied, !named.isDisjoint(with: deletedPlaces) {
                    deleted[path, default: []].append(declaration.range)
                }
            }
        }
        let edits = deleted.mapValues { ranges in
            ranges.filter { range in !ranges.contains { $0 != range && $0.contains(range.lowerBound) } }.map {
                (range: $0, replacement: "")
            }
        }
        try await expectCompiling(builds: builds, with: edits)
    }

    /// The facts of each fixture file at `paths`, relative to the fixtures.
    private static func facts(of paths: some Collection<String>) async throws -> [String: FileFacts] {
        let paths = Array(paths)
        let files = paths.map { path in
            StoreModel.File(path: path, storedPath: FixtureScan.fixtures.appendingPathComponent(path).fileSystemPath)
        }
        // A fixture's chain is deeper than the stack of a test's thread holds.
        return Dictionary(uniqueKeysWithValues: zip(paths, try await SourceParsing.parse(files).map(\.facts)))
    }

    /// The edits that delete each unused import `findings` holds and lower each keyword.
    private func importsAndKeywordsEdited(by findings: [Finding]) async throws -> [String: [Edit]] {
        let facts = try await Self.facts(of: Set(findings.map(\.path)))
        var edits: [String: [Edit]] = [:]
        for finding in findings {
            guard case .position(let line, let column) = finding.place else {
                Issue.record("\(finding) is at no position")
                continue
            }
            let position = Position(line: line, column: column)
            let facts = facts[finding.path]!
            if finding.kind == .unusedImport {
                let imported = try #require(
                    facts.imports.first { $0.range.lowerBound == position }, "\(finding) is at no import")
                edits[finding.path, default: []].append((imported.range, ""))
                continue
            }
            let written = try #require(
                facts.declarations.first { declaration in
                    declaration.modifiers.contains { $0.position == position && $0.detail == nil }
                }, "\(finding) is at no keyword")
            let keyword = written.modifiers.first { $0.position == position }!.name
            let end = Position(line: line, column: column + keyword.utf8.count)
            edits[finding.path, default: []].append(
                written.kind == .extension
                    ? (position..<Position(line: line, column: end.column + 1), "")
                    : (position..<end, "internal"))
        }
        return edits
    }

    /// Makes `edits`, apart, in a copy of the fixtures, by path, and expects each of `builds` to compile it with no
    /// warning the build did not give the fixtures.
    private func expectCompiling(builds: [FixtureScan.Build], with edits: [String: [Edit]]) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-edits-\(UUID().uuidString)", isDirectory: true)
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
        var editsByFile: [String: [Edit]] = [:]
        for (path, edits) in edits {
            let file = root.appendingPathComponent(path)
            var source = try String(contentsOf: file, encoding: .utf8)
            for edit in edits.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
                source.replaceSubrange(
                    source.index(at: edit.range.lowerBound)..<source.index(at: edit.range.upperBound),
                    with: edit.replacement)
            }
            try source.write(to: file, atomically: true, encoding: .utf8)
            editsByFile["sources/\(path)"] = edits.sorted { $0.range.lowerBound < $1.range.lowerBound }
        }
        let compiled = try FixtureScan.compile(sourcesAt: root, in: directory, indexing: false, builds: builds)
        for build in builds {
            var before = Dictionary(fixture.warnings[build]!.map { ($0, 1) }, uniquingKeysWith: +)
            for edited in compiled[build]! {
                let warning = FixtureScan.Warning(
                    path: edited.path,
                    position: edited.position.map { unedited($0, editsByFile[edited.path, default: []]) },
                    message: edited.message)
                before[warning, default: 0] -= 1
                #expect(before[warning]! >= 0, "a warning the edits gave the \(build) build: \(edited)")
            }
        }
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
            case "unjudged": kind = .unjudgedImports
            case "redundant-public": kind = .redundantPublic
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
            case .redundantPublic:
                subject = String(
                    try #require(words.last.flatMap { words.count == 2 ? $0 : nil }, "no subject at \(location)"))
                let keyword = subject.prefix { $0 != " " }
                column = try #require(word(keyword, in: declaration), "no \(keyword) at \(location)")
            case .unjudgedImports:
                subject = String(
                    try #require(words.last.flatMap { words.count == 2 ? $0 : nil }, "no subject at \(location)"))
                column = try #require(unjudgedCode(subject, in: declaration), "no code at \(location)")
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
            case .uncompiledFile:
                // No marker names it: the files a build did not compile are each build's sources' complement.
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

/// An edit of a fixture file: the text in `range` replaced with `replacement`, which is on one line.
private typealias Edit = (range: Range<Position>, replacement: String)

/// Where the text at `position` of a file was before `edits`, sorted and apart.
private func unedited(_ position: Position, _ edits: [Edit]) -> Position {
    // An original position after the last edit seen is the edited one moved by these lines, and on the edited line
    // the last edit ends on, by this many columns.
    var lines = 0
    var columns: (line: Int, count: Int)?
    for edit in edits {
        let line = edit.range.lowerBound.line - lines
        let start = edit.range.lowerBound.column - (columns?.line == line ? columns!.count : 0)
        let end = start + edit.replacement.utf8.count
        if position < Position(line: line, column: start) {
            break
        }
        if position < Position(line: line, column: end) {
            return edit.range.lowerBound
        }
        lines = edit.range.upperBound.line - line
        columns = (line, edit.range.upperBound.column - end)
    }
    return Position(
        line: position.line + lines, column: position.column + (columns?.line == position.line ? columns!.count : 0))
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

/// Where the code that leaves its file's imports unjudged, as `subject` says, is written in `line`: a clause at its
/// `#`, an `@main` type at its attribute, a closure at its line's first `{`, a member at the first word of its name
/// written after a `.`, or else the first, and anything else at the first word of the first name `subject` quotes.
private func unjudgedCode(_ subject: String, in line: Substring) -> String.Index? {
    if subject.hasPrefix("clause ") {
        return line.firstIndex(of: "#")
    }
    if subject.hasPrefix("@main ") {
        return line.range(of: "@main")?.lowerBound
    }
    if subject.hasPrefix("closure ") {
        return line.firstIndex(of: "{")
    }
    guard let name = subject.split(separator: "'", omittingEmptySubsequences: false).dropFirst().first else {
        return nil
    }
    if subject.hasPrefix("member "), let dot = line.range(of: ".\(name)"),
        let named = word(name, in: line[dot.lowerBound...])
    {
        return named
    }
    return word(name, in: line)
}

/// Where `word` is first written in `line` as a word of its own.
private func word(_ word: Substring, in line: Substring) -> String.Index? {
    var start = line.startIndex
    while let found = line[start...].range(of: word) {
        let startsWord = found.lowerBound == line.startIndex
            || !line[line.index(before: found.lowerBound)].isIdentifierCharacter
        let endsWord = found.upperBound == line.endIndex || !line[found.upperBound].isIdentifierCharacter
        if startsWord, endsWord {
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
