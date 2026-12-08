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

    @Test func combiningIsCommutativeAssociativeAndIdempotent() throws {
        var generator = SeededGenerator(seed: 0x5eed)
        for _ in 0..<500 {
            let (a, b, c) = (generator.build().verdicts, generator.build().verdicts, generator.build().verdicts)
            #expect(try a.combined(with: b) == b.combined(with: a))
            #expect(try a.combined(with: b).combined(with: c) == a.combined(with: b.combined(with: c)))
            #expect(try a.combined(with: a) == a)
        }
    }

    @Test func combinedFindingsAreWhatTheBuildsShowTogether() throws {
        var generator = SeededGenerator(seed: 0xc0b1)
        for _ in 0..<2000 {
            let builds = (0..<Int.random(in: 1...3, using: &generator)).map { _ in generator.build() }
            let combined = try builds.dropFirst().reduce(builds[0].verdicts) { try $0.combined(with: $1.verdicts) }
            #expect(combined.findings == expectedFindings(of: builds))
        }
    }

    @Test func aFileHoldsTheVerdictsWrittenToIt() throws {
        var generator = SeededGenerator(seed: 0xf11e)
        for _ in 0..<500 {
            let verdicts = generator.build().verdicts
            let read = try Verdicts(decoding: verdicts.encoded(), from: "verdicts.json")
            #expect(read == verdicts)
            #expect(try read.report() == verdicts.report())
        }
    }

    @Test(arguments: FixtureScan.Build.allCases)
    func writingWhatAFileHoldsWritesTheSameBytes(build: FixtureScan.Build) throws {
        try withTemporaryDirectory { directory in
            let first = directory.appendingPathComponent("first.json").fileSystemPath
            let second = directory.appendingPathComponent("second.json").fileSystemPath
            try fixture.scans[build]!.write(to: first)
            let read = try Verdicts(readingFrom: first)
            try read.write(to: second)
            #expect(try read.report() == fixture.scans[build]!.report())
            #expect(try Data(contentsOf: URL(fileURLWithPath: first)) == Data(contentsOf: URL(fileURLWithPath: second)))
        }
    }

    @Test func twoScansOfAStoreWriteTheSameBytes() async throws {
        let again = try await Verdicts(
            scanning: fixture.contents[.left]!, tree: SourceTree(root: fixture.root))
        #expect(again.encoded() == fixture.scans[.left]!.encoded())
    }

    @Test func combiningOneFileReportsWhatItsScanReports() throws {
        let tree = try SourceTree(root: fixture.root)
        try withTemporaryDirectory { directory in
            let file = directory.appendingPathComponent("debug.json").fileSystemPath
            try fixture.scan.write(to: file)
            let excluded = [try Glob("Library", in: tree), try #require(Glob(rootRelative: "**/Fakes.swift"))]
            #expect(try Report(combining: [file], excluding: excluded) == fixture.scan.report(excluding: excluded))
        }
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

    @Test func aFileCutShortIsRefusedAsOne() throws {
        let encoded = fixture.scans[.left]!.encoded()
        let error = #expect(throws: VerdictFileError.self) {
            try Verdicts(decoding: encoded.prefix(200), from: "cut.json")
        }
        #expect(error?.description == "cut.json is not a verdict file: it is not JSON, or is cut short")
    }

    /// What no scan writes, written into a file of the format.
    enum Malformation: CaseIterable {
        case placeTwice
        case negativeLine
        case noteOfADeclarationsKind
        case undecidedByNothing
        case keywordAtNoPlace
        case twoRulesFromOneSet
        case ruleWaitingOnNothing
        case ruleKeepingNothing
        case indexTwiceInARule
        case keepUntilNoClause
        case keywordPlaceTwice
        case judgedKeywordKept
        case raisedPlaceTwice

        /// How the refusal ends: what is wrong, and where for what decoding refuses.
        var reason: String {
            switch self {
            case .placeTwice: "two verdicts on "
            // Foundation's own message, which says where on no platform.
            case .negativeLine: "of its format: at "
            case .noteOfADeclarationsKind: "no note is of the kind unused"
            case .undecidedByNothing: "is held back by nothing"
            case .keywordAtNoPlace: "no place of the rules has the index"
            case .twoRulesFromOneSet: "two rules apply once"
            case .ruleWaitingOnNothing: "at publicKeywords.keeping.rules.0.0: it lists nothing"
            case .ruleKeepingNothing: "at publicKeywords.keeping.rules.0.1: it lists nothing"
            case .indexTwiceInARule: "at publicKeywords.keeping.rules.0.0: it lists 0 twice"
            case .keepUntilNoClause: "at publicKeywords.keeping.untilCompiled.0.by: it lists nothing"
            case .keywordPlaceTwice: "at publicKeywords.keeping.places: it lists"
            case .judgedKeywordKept: "is kept whatever else is, and judged or ruled on"
            case .raisedPlaceTwice: "two verdicts on "
            }
        }

        func apply(to file: inout [String: Any]) {
            func editKeeping(_ edit: (inout [String: Any]) -> Void) {
                var keywords = file["publicKeywords"] as! [String: Any]
                var keeping = keywords["keeping"] as! [String: Any]
                edit(&keeping)
                keywords["keeping"] = keeping
                file["publicKeywords"] = keywords
            }
            switch self {
            case .placeTwice:
                var declarations = file["declarations"] as! [String: Any]
                let listed = declarations["listed"] as! [[String: Any]]
                declarations["used"] = (declarations["used"] as! [Any]) + [listed[0]["at"]!]
                file["declarations"] = declarations
            case .negativeLine:
                var declarations = file["declarations"] as! [String: Any]
                declarations["used"] = (declarations["used"] as! [Any]) + [[0, -5, 1]]
                file["declarations"] = declarations
            case .noteOfADeclarationsKind:
                file["notes"] =
                    (file["notes"] as! [Any]) + [
                        ["kind": "unused", "path": 0, "line": 1, "column": 1, "subject": "struct 'S'"]
                    ]
            case .undecidedByNothing:
                var parameters = file["parameters"] as! [String: Any]
                parameters["undecided"] = [
                    ["at": [0, 1, 1], "by": [Any](), "blockers": [Any](), "subject": "parameter 'a' of 'f(a:)'"]
                ]
                file["parameters"] = parameters
            case .keywordAtNoPlace:
                var keywords = file["publicKeywords"] as! [String: Any]
                let count = ((keywords["keeping"] as! [String: Any])["places"] as! [Any]).count
                keywords["judged"] = [["at": count, "declarations": [Any](), "subject": "public struct 'S'"]]
                file["publicKeywords"] = keywords
            case .twoRulesFromOneSet:
                editKeeping { $0["rules"] = [[[0], [1]], [[0], [2]]] }
            case .ruleWaitingOnNothing:
                editKeeping { $0["rules"] = [[[Any](), [0]]] }
            case .ruleKeepingNothing:
                editKeeping { $0["rules"] = [[[0], [Any]()]] }
            case .indexTwiceInARule:
                editKeeping { $0["rules"] = [[[0, 0], [1]]] }
            case .keepUntilNoClause:
                editKeeping { $0["untilCompiled"] = [["by": [Any](), "keep": [0]]] }
            case .keywordPlaceTwice:
                editKeeping { keeping in
                    let places = keeping["places"] as! [Any]
                    keeping["places"] = places + [places[0]]
                }
            case .judgedKeywordKept:
                let judged = (file["publicKeywords"] as! [String: Any])["judged"] as! [[String: Any]]
                editKeeping { keeping in
                    let places = keeping["places"] as! [Any]
                    keeping["kept"] = (keeping["kept"] as! [Any]) + [places[judged[0]["at"] as! Int]]
                }
            case .raisedPlaceTwice:
                var directives = file["directives"] as! [String: Any]
                directives["shipping"] = [
                    "alive": [[0, 1, 1]], "undecided": [["at": [0, 1, 1], "by": [[0, 2, 1]]]],
                ]
                file["directives"] = directives
            }
        }
    }

    @Test(arguments: Malformation.allCases)
    func aFileHoldingWhatNoScanWritesIsRefused(malformation: Malformation) throws {
        var file = try #require(
            try JSONSerialization.jsonObject(with: fixture.scans[.left]!.encoded()) as? [String: Any])
        malformation.apply(to: &file)
        let error = #expect(throws: VerdictFileError.self) {
            try Verdicts(decoding: JSONSerialization.data(withJSONObject: file), from: "changed.json")
        }
        #expect(error?.description.hasPrefix("changed.json is not a verdict file of its format: ") == true)
        #expect(error?.description.contains(malformation.reason) == true, "\(error?.description ?? "")")
    }

    @Test func digestsAreFNV1aOfTheContentsWithLineFeeds() {
        // Published FNV-1a 64-bit test vectors.
        #expect(ContentDigest(of: Data()).hex == "cbf29ce484222325")
        #expect(ContentDigest(of: Data("a".utf8)).hex == "af63dc4c8601ec8c")
        #expect(ContentDigest(of: Data("foobar".utf8)).hex == "85944171f73967e8")
        let lineFeeds = ContentDigest(of: Data("a\nb\n\nc".utf8))
        #expect(ContentDigest(of: Data("a\r\nb\r\n\r\nc".utf8)) == lineFeeds)
        #expect(ContentDigest(of: Data("a\rb\r\rc".utf8)) == lineFeeds)
        #expect(ContentDigest(of: Data("a\nb\nc".utf8)) != lineFeeds)
    }

    @Test func filesOfScansThatReadAFileDifferentlyAreRefused() throws {
        let left = fixture.scans[.left]!
        var other = fixture.scans[.right]!
        other.digests["Portable/Portable.swift"] = ContentDigest(value: 1)
        try withTemporaryDirectory { directory in
            let leftFile = directory.appendingPathComponent("left.json").fileSystemPath
            let otherFile = directory.appendingPathComponent("other.json").fileSystemPath
            try left.write(to: leftFile)
            try other.write(to: otherFile)
            let error = #expect(throws: VerdictFileError.self) {
                try Report(combining: [leftFile, otherFile])
            }
            for named in ["Portable/Portable.swift", leftFile, otherFile] {
                #expect(error?.description.contains(named) == true)
            }
        }
        other.digests = other.digests.filter { left.digests[$0.key] == nil }
        #expect(try left.combined(with: other).digests.count == left.digests.count + other.digests.count)
    }

    @Test func anUnreadableResourceIsDescribedAlikeInEveryLanguage() {
        func error(_ description: String) -> NSError {
            NSError(domain: NSCocoaErrorDomain, code: 257, userInfo: [NSLocalizedDescriptionKey: description])
        }
        let english = SourceTree.reason(error("The file couldn’t be opened."))
        #expect(english == SourceTree.reason(error("Le fichier n’a pas pu être ouvert.")))
        #expect(!english.contains("opened"))
    }

    private func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-verdicts-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }
        try body(directory)
    }
}

/// One build's verdicts as the generator draws them, before `Verdicts` holds them as a scan writes them.
private struct GeneratedBuild {
    enum Declaration {
        case used
        case usedTestOrDebugCode
        case listed(
            DeclarationVerdict.Use, mayUse: Set<PathPosition>, inTests: Set<PathPosition>, subject: String,
            within: Set<PathPosition>)
    }

    var compiledClauses: Set<PathPosition>
    var declarations: [PathPosition: Declaration]
    /// For what ships and for everything compiled, rules over declarations' places and others', as `KeepRules` holds
    /// them unsimplified.
    var declarationRules: (shipping: KeepRules, anywhere: KeepRules)
    var needs: Needs
    var directives: Raises
    var ignored: [IgnoreSite: Raises]
    var exempted: [IgnoreSite: Needs]
    var keywords: [PathPosition: PublicKeyword]
    var keywordRules: [Set<PathPosition>: Set<PathPosition>]
    var keywordsUntilCompiled: [Set<PathPosition>: Set<PathPosition>]
    var ignoredKeywords: [IgnoreSite: Set<PathPosition>]
    var notes: Set<Note>
    /// Each Swift file the build found under the root besides those its places are in, and whether it compiled it.
    var swiftFiles: [String: Bool]

    var verdicts: Verdicts {
        Verdicts(
            digests: Dictionary(
                uniqueKeysWithValues: (SeededGenerator.paths + swiftFiles.filter(\.value).keys).map { path in
                    (path, ContentDigest(of: Data(path.utf8)))
                }),
            compiledClauses: compiledClauses,
            declarations: declarations.mapValues { declaration in
                switch declaration {
                case .used: .used
                case .usedTestOrDebugCode: .usedTestOrDebugCode
                case .listed(let use, let mayUse, let inTests, let subject, let within):
                    .listed(use, mayUse: mayUse, mayUseInTestsOrDebugCode: inTests, subject: subject, within: within)
                }
            },
            declarationRules: DeclarationRules(
                shipping: declarationRules.shipping.simplified(), anywhere: declarationRules.anywhere.simplified()),
            needs: needs, directives: directives, ignored: ignored, exempted: exempted,
            publicKeywords: PublicKeywords(
                judged: keywords, rules: KeepRules(rules: keywordRules, untilCompiled: keywordsUntilCompiled),
                ignored: ignoredKeywords
            ).simplified(),
            notes: notes, testModules: [:], uncompiledSwiftFiles: Set(swiftFiles.filter { !$0.value }.keys))
    }
}

/// What the combined report of `builds` lists, read off each build's verdicts, directives and rules as a combined
/// finding is defined: a declaration some build lists, in the section that what ships and what anything compiled keeps
/// of it put it in — the most any build shows, raised by every build's directives and rules, undecided while a clause
/// no build compiled may raise it — and left out for a type it is within only where every build that lists it is
/// within that type; a parameter or an import every build's verdicts and directives together show unneeded; the code
/// that holds back an import none of them shows needed or not judged, which a build cannot judge or no build compiled;
/// a keyword some build judged that is outside the least set every build's rules hold of, given what is unused and
/// compiled and what ignores cover; an ignore on declarations some build judged that, were it the only directive, would
/// change no section, parameter, import or code holding one back and keep no keyword some build judged; a directive on
/// an import or a parameter's name some build judged that, with every build's ignores on declarations and no other
/// directive, would change no parameter, import or code holding one back; and a Swift file some build found that no
/// build compiled.
private func expectedFindings(of builds: [GeneratedBuild]) -> [Finding] {
    let compiled = builds.reduce(into: Set<PathPosition>()) { $0.formUnion($1.compiledClauses) }
    // How alive each place is in what ships and in everything compiled: no clause any build compiled leaves anything
    // undecided, and every rule of every build, iterated in turn, raises what it keeps to the least of what its set's
    // places are, until no rule raises anything.
    typealias Value = Aliveness<PathPosition>
    func settled(_ value: Value) -> Value {
        guard case .undecided(let clauses) = value else {
            return value
        }
        let open = clauses.subtracting(compiled)
        return open.isEmpty ? .dead : .undecided(by: open)
    }
    func most(_ first: Value, _ second: Value) -> Value {
        switch (first, second) {
        case (.alive, _), (_, .alive): .alive
        case (.dead, let other), (let other, .dead): other
        case (.undecided(let one), .undecided(let other)): .undecided(by: one.union(other))
        }
    }
    func least(_ first: Value, _ second: Value) -> Value {
        switch (first, second) {
        case (.dead, _), (_, .dead): .dead
        case (.alive, let other), (let other, .alive): other
        case (.undecided(let one), .undecided(let other)): .undecided(by: one.union(other))
        }
    }
    func fixedPoint(_ initial: [PathPosition: Value], _ rules: [KeepRules]) -> [PathPosition: Value] {
        var values = initial.mapValues(settled)
        func raise(_ place: PathPosition, _ value: Value) -> Bool {
            let raised = most(values[place, default: .dead], settled(value))
            defer { values[place] = raised }
            return raised != values[place, default: .dead]
        }
        var changed = true
        while changed {
            changed = false
            for rules in rules {
                for (clauses, places) in rules.untilCompiled {
                    for place in places where raise(place, .undecided(by: clauses)) {
                        changed = true
                    }
                }
                for (once, places) in rules.rules {
                    let value = once.reduce(Value.alive) { least($0, values[$1, default: .dead]) }
                    for place in places where value != .dead && raise(place, value) {
                        changed = true
                    }
                }
            }
        }
        return values
    }
    var isProduction: [PathPosition: Bool] = [:]
    var shipping: [PathPosition: Value] = [:]
    var anywhere: [PathPosition: Value] = [:]
    var subjects: [PathPosition: [String]] = [:]
    var within: [PathPosition: Set<PathPosition>] = [:]
    for build in builds {
        for (place, declaration) in build.declarations {
            let (ships, inShipping, inAnywhere): (Bool, Value, Value)
            switch declaration {
            case .used:
                (ships, inShipping, inAnywhere) = (true, .alive, .alive)
            case .usedTestOrDebugCode:
                (ships, inShipping, inAnywhere) = (false, .dead, .alive)
            case .listed(let use, let clauses, let otherClauses, let subject, let types):
                // Only a build that may ship it can show it used; any build can show it kept alive.
                ships = use == .unused || use == .usedOnlyByTestsOrDebugCode
                let isKeptAlive = use == .usedOnlyByTestsOrDebugCode || use == .usedTestOrDebugCode
                let mayKeepAlive = clauses.union(otherClauses)
                inShipping = ships && !clauses.isEmpty ? .undecided(by: clauses) : .dead
                inAnywhere = isKeptAlive ? .alive : mayKeepAlive.isEmpty ? .dead : .undecided(by: mayKeepAlive)
                subjects[place, default: []].append(subject)
                within[place] = within[place]?.intersection(types) ?? types
            }
            isProduction[place, default: false] = isProduction[place, default: false] || ships
            shipping[place] = most(shipping[place, default: .dead], inShipping)
            anywhere[place] = most(anywhere[place, default: .dead], inAnywhere)
        }
    }
    // The section of each place some build lists, when `raises` raise what the builds show with no directive.
    typealias Section = (kind: Finding.Kind, subject: String, within: Set<PathPosition>)
    func sections(raisedBy raises: [Raises]) -> [PathPosition: Section] {
        var raisedShipping = shipping
        var raisedAnywhere = anywhere
        for raised in raises {
            for (place, value) in raised.shipping {
                raisedShipping[place] = most(raisedShipping[place, default: .dead], value)
            }
            for (place, value) in raised.anywhere {
                raisedAnywhere[place] = most(raisedAnywhere[place, default: .dead], value)
            }
        }
        raisedShipping = fixedPoint(raisedShipping, builds.map(\.declarationRules.shipping))
        raisedAnywhere = fixedPoint(raisedAnywhere, builds.map(\.declarationRules.anywhere))
        var sections: [PathPosition: Section] = [:]
        for (place, subjects) in subjects {
            let inShipping = raisedShipping[place, default: .dead]
            let inAnywhere = raisedAnywhere[place, default: .dead]
            let kind: Finding.Kind
            if isProduction[place]! {
                switch (inShipping, inAnywhere) {
                case (.alive, _): continue
                case (.dead, .alive): kind = .usedOnlyByTestsOrDebugCode
                case (.dead, .dead): kind = .unused
                default: kind = .undecided
                }
            } else {
                switch inAnywhere {
                case .alive: continue
                case .dead: kind = .unused
                case .undecided: kind = .undecided
                }
            }
            sections[place] = (kind, subjects.min()!, within[place]!)
        }
        return sections
    }
    // What the report lists of a parameter or an import at `place`, from the needs every build shows of it.
    func reported(_ needs: [Need]) -> String? {
        var subjects: [String] = []
        var mayNeed = Set<PathPosition>()
        var isHeldBack = false
        for case .unneeded(let subject) in needs {
            subjects.append(subject)
        }
        for case .undecided(let subject, let clauses, let blockers) in needs {
            subjects += subject.map { [$0] } ?? []
            mayNeed.formUnion(clauses)
            isHeldBack = isHeldBack || !blockers.isEmpty
        }
        let isVetoed = needs.contains { $0 == .needed || $0 == .notJudged }
        return !isVetoed && !isHeldBack && mayNeed.isSubset(of: compiled) ? subjects.min() : nil
    }
    // What holds back the report of an import no build shows needed or not judged, from the needs every build shows
    // of it: the code any build cannot judge, and each clause one may need it in that no build compiled.
    func heldBack(_ needs: [Need]) -> Set<Blocker> {
        guard !needs.contains(where: { $0 == .needed || $0 == .notJudged }) else {
            return []
        }
        var blocking = Set<Blocker>()
        for case .undecided(_, let clauses, let blockers) in needs {
            blocking.formUnion(blockers)
            for clause in clauses where !compiled.contains(clause) {
                blocking.insert(
                    Blocker(
                        place: clause,
                        subject: "clause no compilation compiled, until a build that compiles it is combined"))
            }
        }
        return blocking
    }
    // What holds back the report of every import, when `raises` raise what the builds show.
    func heldBack(raisedBy raises: [Needs]) -> Set<Blocker> {
        Set((builds.map(\.needs) + raises).flatMap(\.imports.keys)).reduce(into: []) { blocking, place in
            blocking.formUnion(heldBack(needs(at: place, \.imports, raisedBy: raises)))
        }
    }
    let needKinds: [(Finding.Kind, KeyPath<Needs, [PathPosition: Need]>)] = [
        (.unusedParameter, \.parameters), (.unusedImport, \.imports),
    ]
    // What every build shows at `place` with no directive, and what each of `raises` raises there.
    func needs(
        at place: PathPosition, _ kind: KeyPath<Needs, [PathPosition: Need]>, raisedBy raises: [Needs]
    ) -> [Need] {
        (builds.map(\.needs) + raises).compactMap { $0[keyPath: kind][place] }
    }
    // Whether `raises` change what the report lists of a parameter or an import that `base` raises, or of the code that
    // holds back the report of an import.
    func changesNeeds(_ raises: [Needs], over base: [Needs]) -> Bool {
        needKinds.contains { _, kind in
            Set(raises.flatMap { $0[keyPath: kind].keys }).contains { place in
                reported(needs(at: place, kind, raisedBy: base))
                    != reported(needs(at: place, kind, raisedBy: base + raises))
            }
        } || heldBack(raisedBy: base) != heldBack(raisedBy: base + raises)
    }

    let reportedSections = sections(raisedBy: builds.map(\.directives))
    var findings = builds.reduce(into: Set<Note>()) { $0.formUnion($1.notes) }.map(\.finding)
    for (place, section) in reportedSections
    where !section.within.contains(where: { reportedSections[$0]?.kind == section.kind }) {
        findings.append(Finding(section.kind, at: place, subject: section.subject))
    }
    let ignoredNeeds = builds.map(\.directives.needs)
    let everyDirective = ignoredNeeds + builds.flatMap(\.exempted.values)
    for (kind, path) in needKinds {
        for place in Set((builds.map(\.needs) + everyDirective).flatMap { $0[keyPath: path].keys }) {
            if let subject = reported(needs(at: place, path, raisedBy: everyDirective)) {
                findings.append(Finding(kind, at: place, subject: subject))
            }
        }
    }
    for blocker in heldBack(raisedBy: everyDirective) {
        findings.append(Finding(.unjudgedImports, at: blocker.place, subject: blocker.subject))
    }
    func closure(_ start: Set<PathPosition>) -> Set<PathPosition> {
        var kept = start
        while true {
            let before = kept.count
            for build in builds {
                for (once, places) in build.keywordRules where once.isSubset(of: kept) {
                    kept.formUnion(places)
                }
            }
            if kept.count == before {
                return kept
            }
        }
    }
    var seeds = Set<PathPosition>()
    var covered: [IgnoreSite: Set<PathPosition>] = [:]
    for build in builds {
        for (place, keyword) in build.keywords
        where keyword.declarations.contains(where: { reportedSections[$0]?.kind == .unused }) {
            seeds.insert(place)
        }
        for (clauses, places) in build.keywordsUntilCompiled where !clauses.isSubset(of: compiled) {
            seeds.formUnion(places)
        }
        covered.merge(build.ignoredKeywords) { $0.union($1) }
    }
    let judged = Set(builds.flatMap(\.keywords.keys))
    let unignored = closure(seeds)
    let kept = closure(unignored.union(covered.values.joined()))
    for place in judged.subtracting(kept) {
        let subject = builds.compactMap { $0.keywords[place]?.subject }.min()!
        findings.append(Finding(.redundantPublic, at: place, subject: subject))
    }
    func keepsKeyword(_ site: IgnoreSite) -> Bool {
        !closure(unignored.union(covered[site] ?? [])).subtracting(unignored).isDisjoint(with: judged)
    }
    let unignoredSections = sections(raisedBy: []).mapValues(\.kind)
    for site in Set(builds.flatMap(\.ignored.keys)) where !keepsKeyword(site) {
        let raises = builds.compactMap { $0.ignored[site] }
        if sections(raisedBy: raises).mapValues(\.kind) == unignoredSections,
            !changesNeeds(raises.map(\.needs), over: [])
        {
            findings.append(Finding(.superfluousIgnore, at: site.place, subject: site.subject))
        }
    }
    for site in Set(builds.flatMap(\.exempted.keys))
    where !changesNeeds(builds.compactMap { $0.exempted[site] }, over: ignoredNeeds) {
        findings.append(Finding(.superfluousIgnore, at: site.place, subject: site.subject))
    }
    let found = Set(builds.flatMap(\.swiftFiles.keys))
    for path in found where !builds.contains(where: { $0.swiftFiles[path] == true }) {
        findings.append(Finding(kind: .uncompiledFile, path: path, place: .file, subject: "Swift file"))
    }
    return findings.sorted()
}

/// SplitMix64, so that each run generates the same values.
struct SeededGenerator: RandomNumberGenerator {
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
}

extension SeededGenerator {
    fileprivate static let paths = ["A.swift", "B/C.swift", "B/D.plist"]

    /// A build's verdicts on a few places of two files, so that two builds often judge the same thing and a member is
    /// often within a type another verdict lists, and on a few clauses of each.
    fileprivate mutating func build() -> GeneratedBuild {
        let declared = (1...3).flatMap { line in
            Self.paths.prefix(2).map { PathPosition(path: $0, Position(line: line, column: 1)) }
        }
        let clauses = (1...2).flatMap { line in
            Self.paths.prefix(2).map { PathPosition(path: $0, Position(line: 10 + line, column: 1)) }
        }
        func pick<Element>(_ elements: [Element]) -> Element {
            elements.randomElement(using: &self)!
        }
        func some(_ places: [PathPosition], most: Int) -> Set<PathPosition> {
            Set((0..<Int.random(in: 0...most, using: &self)).map { _ in pick(places) })
        }
        func entries<Key: Hashable, Value>(_ key: () -> Key, _ value: (Key) -> Value) -> [Key: Value] {
            var entries: [Key: Value] = [:]
            for _ in 0..<Int.random(in: 0...6, using: &self) {
                let key = key()
                entries[key] = value(key)
            }
            return entries
        }
        func need(_: PathPosition) -> Need {
            switch Int.random(in: 0..<5, using: &self) {
            case 0: .needed
            case 1: .notJudged
            case 2: .unneeded(pick(["parameter 'a' of 'f(a:)'", "import of 'M'"]))
            default:
                .undecided(
                    subject: pick([nil, "parameter 'a' of 'f(a:)'", "import of 'M'"]),
                    by: some(clauses, most: 2).union([pick(clauses)]), blockers: [])
            }
        }
        // An import's need, which code of its file the build cannot judge can hold back.
        func importNeed(_ place: PathPosition) -> Need {
            guard Bool.random(using: &self) else {
                return need(place)
            }
            let blockers = (1...2).flatMap { line in
                ["member 'm' of a value whose type is not written", "closure in code inlined into other modules"].map {
                    Blocker(place: PathPosition(path: place.path, Position(line: 20 + line, column: 3)), subject: $0)
                }
            }
            let held = Set((0..<Int.random(in: 1...3, using: &self)).map { _ in pick(blockers) })
            return .undecided(subject: "import of 'M'", by: some(clauses, most: 2), blockers: held)
        }
        let subjects = ["class property 'p'", "static property 'p'", "struct 'S'"]
        // The places the report can list, one in each file it cannot, and two the compiler writes at one position.
        let ruled =
            declared + Self.paths.prefix(2).map { PathPosition(path: $0, Position(line: 4, column: 1)) }
            + [1, 2].map { PathPosition(path: Self.paths[0], Position(line: 5, column: 1), compilerWritten: $0) }
        func declarationRules() -> KeepRules {
            KeepRules(
                rules: entries({ some(ruled, most: 2) }) { _ in some(ruled, most: 2).union([pick(ruled)]) },
                untilCompiled: entries({ some(clauses, most: 2).union([pick(clauses)]) }) { _ in
                    some(ruled, most: 2).union([pick(ruled)])
                })
        }
        let keywords = (1...3).flatMap { line in
            Self.paths.prefix(2).map { PathPosition(path: $0, Position(line: line, column: 5)) }
        }
        func value(_: PathPosition) -> Aliveness<PathPosition> {
            pick([.alive, .undecided(by: some(clauses, most: 2).union([pick(clauses)]))])
        }
        func needs() -> Needs {
            Needs(parameters: entries({ pick(declared) }, need), imports: entries({ pick(declared) }, importNeed))
        }
        func raises() -> Raises {
            Raises(shipping: entries({ pick(ruled) }, value), anywhere: entries({ pick(ruled) }, value), needs: needs())
        }
        return GeneratedBuild(
            compiledClauses: some(clauses, most: 3),
            declarations: entries({ pick(declared) }) { place in
                switch Int.random(in: 0..<4, using: &self) {
                case 0: .used
                case 1: .usedTestOrDebugCode
                default:
                    .listed(
                        pick([.unused, .usedOnlyByTestsOrDebugCode, .unusedTestOrDebugCode]),
                        mayUse: some(clauses, most: 2), inTests: some(clauses, most: 2), subject: pick(subjects),
                        within: some(declared.filter { $0 != place }, most: 2))
                }
            },
            declarationRules: (declarationRules(), declarationRules()),
            needs: needs(),
            directives: raises(),
            ignored: entries({ IgnoreSite(place: pick(declared), subject: "// swiffery:ignore") }) { _ in raises() },
            exempted: entries({
                IgnoreSite(
                    place: pick(declared),
                    subject: pick(["// swiffery:ignore - import", "parameter 'a' in // swiffery:ignore:parameters a"]))
            }) { _ in needs() },
            keywords: entries({ pick(keywords) }) { _ in
                PublicKeyword(
                    subject: pick(["public struct 'S'", "open class 'C'"]), declarations: some(declared, most: 2))
            },
            keywordRules: entries({ some(keywords, most: 2) }) { _ in some(keywords, most: 2).union([pick(keywords)]) },
            keywordsUntilCompiled: entries({ some(clauses, most: 2).union([pick(clauses)]) }) { _ in
                some(keywords, most: 2).union([pick(keywords)])
            },
            ignoredKeywords: entries({ IgnoreSite(place: pick(declared), subject: "// swiffery:ignore") }) { _ in
                some(keywords, most: 2).union([pick(keywords)])
            },
            notes: Set(
                entries({
                    Note(
                        kind: pick(Note.Kind.allCases), path: pick(Self.paths),
                        place: pick([.file, .line(Int.random(in: 1...3, using: &self)), .position(line: 1, column: 1)]),
                        subject: pick(["// swiffery: x", "NSApplication"]))
                }) { _ in () }.keys),
            swiftFiles: entries({ pick(["B/E.swift", "F.swift", "G/H.swift"]) }) { _ in Bool.random(using: &self) })
    }
}
