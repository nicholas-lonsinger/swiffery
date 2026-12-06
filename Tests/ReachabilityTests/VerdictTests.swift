import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability
import SourceFacts

@Suite(.fixtureScan)
struct VerdictTests {
    let fixture: FixtureScan

    init() throws {
        fixture = try #require(FixtureScan.current)
    }

    /// Verdicts on a few places of a few files, so that two of them often judge the same thing.
    @Test func combiningIsCommutativeAssociativeAndIdempotent() {
        var generator = SeededGenerator(seed: 0x5eed)
        for _ in 0..<500 {
            let (a, b, c) = (generator.verdicts(), generator.verdicts(), generator.verdicts())
            #expect(a.combined(with: b) == b.combined(with: a))
            #expect(a.combined(with: b).combined(with: c) == a.combined(with: b.combined(with: c)))
            #expect(a.combined(with: a) == a)
        }
    }

    @Test func aFileHoldsTheVerdictsWrittenToIt() throws {
        var generator = SeededGenerator(seed: 0xf11e)
        for _ in 0..<500 {
            let verdicts = generator.verdicts()
            let read = try Verdicts(decoding: verdicts.encoded(), from: "verdicts.json")
            #expect(read == verdicts)
            #expect(read.report == verdicts.report)
        }
    }

    @Test(arguments: FixtureScan.Build.allCases)
    func writingWhatAFileHoldsWritesTheSameBytes(build: FixtureScan.Build) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-verdicts-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }
        let first = directory.appendingPathComponent("first.json").fileSystemPath
        let second = directory.appendingPathComponent("second.json").fileSystemPath
        try fixture.scans[build]!.write(to: first)
        let read = try Verdicts(readingFrom: first)
        try read.write(to: second)
        #expect(read.report == fixture.scans[build]!.report)
        #expect(try Data(contentsOf: URL(fileURLWithPath: first)) == Data(contentsOf: URL(fileURLWithPath: second)))
    }

    @Test func twoScansOfAStoreWriteTheSameBytes() async throws {
        let again = try await Verdicts(
            scanning: fixture.contents[.left]!, tree: SourceTree(root: fixture.root))
        #expect(again.encoded() == fixture.scans[.left]!.encoded())
    }

    @Test func aFileOfAnotherFormatIsRefused() throws {
        let other = "swiffery-verdicts-0000000000000000"
        let json = String(decoding: fixture.scans[.left]!.encoded(), as: UTF8.self)
        let rewritten = json.replacingOccurrences(
            of: "\"format\":\"\(Verdicts.format)\"", with: "\"format\":\"\(other)\"")
        #expect(rewritten != json)
        let error = #expect(throws: VerdictFileError.self) {
            try Verdicts(decoding: Data(rewritten.utf8), from: "old.json")
        }
        #expect(error?.description.contains("old.json") == true)
        #expect(error?.description.contains(other) == true)
        #expect(error?.description.contains(Verdicts.format) == true)
    }
}

/// SplitMix64, so that each run generates the same verdicts.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xbf58_476d_1ce4_e5b9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94d0_49bb_1331_11eb
        return mixed ^ (mixed >> 31)
    }

    mutating func verdicts() -> Verdicts {
        let paths = ["A.swift", "B/C.swift", "B/D.plist"]
        func place() -> PathPosition {
            PathPosition(
                path: paths.randomElement(using: &self)!,
                Position(line: Int.random(in: 1...5, using: &self), column: Int.random(in: 1...2, using: &self)))
        }
        func places(_ most: Int) -> Set<PathPosition> {
            Set((0..<Int.random(in: 0...most, using: &self)).map { _ in place() })
        }
        func pick<Element>(_ elements: [Element]) -> Element {
            elements.randomElement(using: &self)!
        }
        func entries<Key: Hashable, Value>(_ key: () -> Key, _ value: () -> Value) -> [Key: Value] {
            var entries: [Key: Value] = [:]
            for _ in 0..<Int.random(in: 0...8, using: &self) {
                entries[key()] = value()
            }
            return entries
        }
        func need() -> Need {
            pick([.needed, .notJudged, .unneeded("parameter 'a' of 'f(a:)'"), .unneeded("import of 'M'")])
        }
        let subjects = ["class property 'p'", "static property 'p'", "struct 'S'"]
        return Verdicts(
            compiledClauses: places(4),
            declarations: entries(place) {
                Bool.random(using: &self)
                    ? .used
                    : .listed(
                        pick(DeclarationVerdict.Use.allCases), mayUse: places(2), mayUseInTestsOrDebugCode: places(2),
                        subject: pick(subjects), within: places(2))
            },
            parameters: entries(place, need),
            imports: entries(place, need),
            ignores: entries({
                IgnoreSite(
                    place: place(),
                    subject: pick(["// swiffery:ignore", "parameter 'a' in // swiffery:ignore:parameters a"]))
            }) { pick([IgnoreVerdict.superfluous, .needed]) },
            notes: Set(
                entries({
                    Finding(
                        kind: pick([
                            .malformedDirective, .unattachedDirective, .unreadableResource, .unresolvedClassName,
                        ]),
                        path: pick(paths),
                        place: pick([.file, .line(Int.random(in: 1...3, using: &self)), .position(line: 1, column: 1)]),
                        subject: pick(["// swiffery: x", "NSApplication"]))
                }) { () }.keys),
            excluded: Set(pick([[], [Glob(relativePattern: "B")]])))
    }
}
