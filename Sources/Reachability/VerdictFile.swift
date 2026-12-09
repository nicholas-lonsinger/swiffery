import Foundation
import SourceFacts

extension Verdicts {
    /// The name of the format verdict files are written in: `swiffery-verdicts-` and the digest of a specimen's
    /// encoding. It changes when the shape of the encoding does — a key, a case, how a place is written — and not
    /// when what a scan judges does, or the release that writes it.
    static let format =
        "swiffery-verdicts-" + ContentDigest(of: VerdictFile(specimen, format: "", version: "").encoded()).hex

    /// Verdicts holding every verdict, place and kind of note a file can hold.
    private static let specimen: Verdicts = {
        var line = 0
        func place() -> PathPosition {
            line += 1
            return PathPosition(path: "a/b.swift", Position(line: line, column: 2))
        }
        let declarations =
            [DeclarationVerdict.used, .usedTestOrDebugCode]
            + DeclarationVerdict.Use.allCases.map {
                .listed($0, mayUse: [place()], mayUseInTestsOrDebugCode: [place()], subject: "s", within: [place()])
            }
        func needs<Unshown>(unshown: [Unshown]) -> [Need<Unshown>] {
            [
                .unneeded("s"), .undecided(subject: "s", by: [place()]), .undecided(subject: nil, by: [place()]),
                .notJudged, .needed,
            ] + unshown.map { .unshown("s", $0) }
        }
        let parameterNeeds = needs(unshown: [Never]())
        let importNeeds = needs(unshown: [UnshownImport()])
        let keywords = [place(), place()]
        let publicKeywords = PublicKeywords(
            judged: Dictionary(
                uniqueKeysWithValues: keywords.map { ($0, PublicKeyword(subject: "s", declarations: [place()])) }),
            rules: KeepRules(
                rules: [[]: [keywords[0]], [keywords[0]]: [keywords[1]]], untilCompiled: [[place()]: [keywords[1]]]),
            ignored: [IgnoreSite(place: place(), subject: "s"): [keywords[1]]])
        let places: [Finding.Place] = [.file, .line(1), .position(line: 1, column: 2)]
        let declarationPlaces = declarations.map { _ in place() }
        let ruled = [place(), place(), PathPosition(path: "a/b.swift", place().position, compilerWritten: 1)]
        func rules() -> KeepRules {
            KeepRules(
                rules: [[]: [ruled[0], ruled[2]], [ruled[0], declarationPlaces[0]]: [ruled[1]]],
                untilCompiled: [[place()]: [ruled[1]]])
        }
        func everyNeed() -> Needs {
            Needs(
                parameters: Dictionary(uniqueKeysWithValues: parameterNeeds.map { (place(), $0) }),
                imports: Dictionary(uniqueKeysWithValues: importNeeds.map { (place(), $0) }))
        }
        func raises() -> Raises {
            func values() -> [PathPosition: Aliveness<PathPosition>] {
                [place(): .alive, place(): .undecided(by: [place()])]
            }
            return Raises(shipping: values(), anywhere: values(), needs: everyNeed())
        }
        return Verdicts(
            digests: ["a/b.swift": ContentDigest(value: 1)],
            compiledClauses: [place()],
            declarations: Dictionary(uniqueKeysWithValues: zip(declarationPlaces, declarations)),
            declarationRules: DeclarationRules(shipping: rules(), anywhere: rules()),
            needs: everyNeed(),
            directives: raises(),
            ignored: [IgnoreSite(place: place(), subject: "s"): raises()],
            exempted: [IgnoreSite(place: place(), subject: "s"): everyNeed()],
            publicKeywords: publicKeywords,
            notes: Set(
                Note.Kind.allCases.flatMap { kind in
                    places.map { Note(kind: kind, path: "a/c.plist", place: $0, subject: "s") }
                }),
            testModules: ["m": true, "n": false],
            uncompiledSwiftFiles: ["a/d.swift"])
    }()

    /// Writes the verdicts to the file at `path`, as JSON naming `format` and this release; equal verdicts write the
    /// same bytes.
    ///
    /// - Throws: `VerdictFileError` when the file cannot be written.
    public func write(to path: String) throws {
        do {
            try encoded().write(to: URL(fileURLWithPath: path), options: .atomic)
        } catch {
            throw VerdictFileError("cannot write the verdict file \(path): \(error.localizedDescription)")
        }
    }

    /// The verdicts the file at `path` holds.
    ///
    /// - Throws: `VerdictFileError` when the file cannot be read, is not a verdict file, or is one of another format
    ///   or release.
    public init(readingFrom path: String) throws {
        let data: Data
        do {
            data = try Data(contentsOf: URL(fileURLWithPath: path))
        } catch {
            throw VerdictFileError("cannot read the verdict file \(path): \(error.localizedDescription)")
        }
        try self.init(decoding: data, from: path)
    }

    /// The verdicts the files at `paths` hold, combined.
    ///
    /// - Throws: `VerdictFileError` when a file cannot be read, is not a verdict file or is one of another format or
    ///   release, or when two files read a file at one path with different contents.
    init(combining paths: [String]) throws {
        var combined: Verdicts?
        // The first of `paths` that holds a digest of each file.
        var firstReader: [String: String] = [:]
        for path in paths {
            let verdicts = try Verdicts(readingFrom: path)
            do {
                combined = try combined?.combined(with: verdicts) ?? verdicts
            } catch {
                throw VerdictFileError(
                    "\(error.path) is not the same file in the scans of \(firstReader[error.path]!) and \(path): "
                        + "combine the scans of one checkout, each given the same directory of it as its root")
            }
            for file in verdicts.digests.keys where firstReader[file] == nil {
                firstReader[file] = path
            }
        }
        guard let combined else {
            throw VerdictFileError("no verdict file to combine")
        }
        self = combined
    }

    func encoded() -> Data {
        VerdictFile(self, format: Self.format, version: Release.version).encoded()
    }

    /// - Parameter path: What error messages call the file.
    init(decoding data: Data, from path: String) throws {
        struct Header: Decodable {
            let format: String
            /// Absent from a file of another format, and from one that decoding it whole refuses.
            let version: String?
        }
        let decoder = JSONDecoder()
        let header: Header
        do {
            header = try decoder.decode(Header.self, from: data)
        } catch DecodingError.dataCorrupted {
            throw VerdictFileError("\(path) is not a verdict file: it is not JSON, or is cut short")
        } catch {
            throw VerdictFileError("\(path) is not a verdict file: it names no format")
        }
        guard header.format == Self.format else {
            throw VerdictFileError(
                "\(path) holds verdicts in the format \(header.format), and this swiffery reads \(Self.format): scan "
                    + "again with this swiffery")
        }
        // A report is this release's rules applied to what the file holds, which another release may have judged by
        // other rules in a file of the same format.
        if let version = header.version, version != Release.version {
            throw VerdictFileError(
                "\(path) was written by swiffery \(version), and this is swiffery \(Release.version): scan again with "
                    + "this swiffery")
        }
        do {
            self = try decoder.decode(VerdictFile.self, from: data).verdicts()
        } catch let error as DecodingError {
            throw VerdictFileError("\(path) is not a verdict file of its format: \(error.reason)")
        } catch let error as MalformedVerdicts {
            throw VerdictFileError("\(path) is not a verdict file of its format: \(error.reason)")
        }
    }
}

extension Report {
    /// The report of the builds whose verdict files are at `paths`, combined, less the findings in files `excluded`
    /// matches.
    ///
    /// - Throws: `VerdictFileError` when a file cannot be read, is not a verdict file or is one of another format or
    ///   release, or when two files read a file at one path with different contents; `UnmatchedTestModules` when no
    ///   build given a name as a test module has a module so named.
    public init(combining paths: [String], excluding excluded: [Glob] = []) throws {
        self = try Verdicts(combining: paths).report(of: paths.count, excluding: excluded)
    }
}

/// A verdict file that could not be read or written, and why.
public struct VerdictFileError: Error, CustomStringConvertible {
    public let description: String

    init(_ description: String) {
        self.description = description
    }
}

/// What makes a file of the verdict format hold what no scan writes.
private struct MalformedVerdicts: Error {
    let reason: String
}

extension DecodingError {
    /// Where in the file decoding failed, and how.
    fileprivate var reason: String {
        func location(_ path: [any CodingKey]) -> String {
            path.isEmpty
                ? "the top level" : path.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
        }
        return switch self {
        case .keyNotFound(let key, let context): "\(location(context.codingPath + [key])) is missing"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            "at \(location(context.codingPath)): \(context.debugDescription)"
        @unknown default: "\(self)"
        }
    }
}

/// Verdicts as a file holds them: each path once, in a table, and every list sorted.
private struct VerdictFile: Codable {
    var format: String
    /// The release that wrote the file.
    var version: String
    /// Every path a place names, every file the scan read and every Swift file it found and did not compile, sorted by
    /// path.
    var files: [File]
    var compiledClauses: Distinct<At>
    var declarations: Declarations
    var parameters: NeedList
    var imports: ImportNeedList
    var directives: Raised
    var ignored: [IgnoreRaises]
    var exempted: [Exempted]
    var publicKeywords: Keywords
    var notes: [WrittenNote]
    /// Each name the scan was given as a test module, and whether the store has a module so named.
    var testModules: [String: Bool]
    /// The Swift files the scan found and did not compile, by index in `files`.
    var uncompiledSwiftFiles: Distinct<UInt32>

    struct File: Codable {
        var path: String
        /// The digest of the file's contents when the scan read it whole, in hexadecimal.
        var digest: String?
    }

    /// A place, written `[path, line, column]` with the path by index in `files`.
    struct At: Codable, Hashable, Comparable, CustomStringConvertible {
        let path: UInt32
        let line: UInt32
        let column: UInt32
        /// The digest of the USR of the declaration only the compiler writes that it names.
        let compilerWritten: UInt64?

        var description: String {
            "[\(path),\(line),\(column)" + (compilerWritten.map { ",\($0)" } ?? "") + "]"
        }

        static func < (lhs: At, rhs: At) -> Bool {
            (lhs.path, lhs.line, lhs.column, lhs.compilerWritten ?? 0)
                < (rhs.path, rhs.line, rhs.column, rhs.compilerWritten ?? 0)
        }

        init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            path = try container.decode(UInt32.self)
            line = try container.decode(UInt32.self)
            column = try container.decode(UInt32.self)
            compilerWritten = container.isAtEnd ? nil : try container.decode(UInt64.self)
            guard container.isAtEnd else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "a place holds three or four numbers")
            }
        }

        init(path: Int, _ position: Position, compilerWritten: UInt64?) {
            self.path = UInt32(path)
            line = UInt32(position.line)
            column = UInt32(position.column)
            self.compilerWritten = compilerWritten
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            try container.encode(path)
            try container.encode(line)
            try container.encode(column)
            if let compilerWritten {
                try container.encode(compilerWritten)
            }
        }
    }

    struct Declarations: Codable {
        var used: [At] = []
        var usedTestOrDebugCode: [At] = []
        var listed: [Listed] = []
        var keeping: DeclarationKeeping
    }

    /// The rules of `DeclarationRules`.
    struct DeclarationKeeping: Codable {
        var shipping: Keeping
        var anywhere: Keeping
    }

    struct Listed: Codable {
        var at: At
        var use: String
        var subject: String
        var within: Distinct<At>
        var mayUse: Distinct<At>
        var mayUseInTestsOrDebugCode: Distinct<At>
    }

    /// What each parameter needs.
    struct NeedList: NeedListing {
        var needed: [At] = []
        var notJudged: [At] = []
        var unneeded: [Subject] = []
        var undecided: [Undecided] = []

        var unshownNeeds: [(Subject, Never)] {
            get { [] }
            set {}
        }
    }

    /// What each import needs.
    struct ImportNeedList: NeedListing {
        var needed: [At] = []
        var notJudged: [At] = []
        var unneeded: [Subject] = []
        var undecided: [Undecided] = []
        var unshown: [Subject] = []

        var unshownNeeds: [(Subject, UnshownImport)] {
            get { unshown.map { ($0, UnshownImport()) } }
            set { unshown = newValue.map(\.0) }
        }
    }

    struct Undecided: Codable {
        var at: At
        var by: NonEmpty<At>
        var subject: String?
    }

    /// What `Raises` holds.
    struct Raised: Codable {
        var shipping: Values
        var anywhere: Values
        var parameters: NeedList
        var imports: ImportNeedList
    }

    /// How alive places are, but those dead.
    struct Values: Codable {
        var alive: [At] = []
        var undecided: [UndecidedPlace] = []
    }

    struct UndecidedPlace: Codable {
        var at: At
        var by: NonEmpty<At>
    }

    /// What an `ignore` or `ignore:all` directive raises.
    struct IgnoreRaises: Codable {
        var at: At
        var subject: String
        var raises: Raised
    }

    /// What an ignore directive on an import, or a name an `ignore:parameters` directive lists, raises.
    struct Exempted: Codable {
        var at: At
        var subject: String
        var parameters: NeedList
        var imports: ImportNeedList
    }

    /// Keywords and the rules over them; each keyword is named by its index in `keeping.places`.
    struct Keywords: Codable {
        var keeping: Keeping
        var judged: [Keyword] = []
        var ignored: [Ignored] = []
    }

    /// Rules over places, as `KeepRules` holds them.
    struct Keeping: Codable {
        /// The places the rules keep whatever else is kept.
        var kept: Distinct<At>
        /// Every other place the rules name and the places named with them, sorted; the rules name each by its index.
        var places: Distinct<At>
        var rules: [Rule] = []
        var untilCompiled: [UntilCompiled] = []
    }

    struct Keyword: Codable {
        var at: UInt32
        var subject: String
        var declarations: Distinct<At>
    }

    /// A rule, written as two lists: once the places of the first are kept, those of the second are.
    struct Rule: Codable {
        let once: NonEmpty<UInt32>
        let keep: NonEmpty<UInt32>

        init(once: NonEmpty<UInt32>, keep: NonEmpty<UInt32>) {
            self.once = once
            self.keep = keep
        }

        init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            once = try container.decode(NonEmpty<UInt32>.self)
            keep = try container.decode(NonEmpty<UInt32>.self)
            guard container.isAtEnd else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "a rule holds two lists")
            }
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            try container.encode(once)
            try container.encode(keep)
        }
    }

    struct UntilCompiled: Codable {
        var by: NonEmpty<At>
        var keep: NonEmpty<UInt32>
    }

    /// The keywords an ignore directive covers.
    struct Ignored: Codable {
        var at: At
        var subject: String
        var keep: NonEmpty<UInt32>
    }

    struct Subject: Codable {
        var at: At
        var subject: String
    }

    /// A note, with its line and column where its place has them.
    struct WrittenNote: Codable {
        var kind: String
        var path: UInt32
        var line: UInt32?
        var column: UInt32?
        var subject: String
    }

    init(_ verdicts: Verdicts, format: String, version: String) {
        var named = Set(verdicts.digests.keys)
        named.formUnion(verdicts.compiledClauses.map(\.path))
        for (place, verdict) in verdicts.declarations {
            named.insert(place.path)
            if case .listed(let listed) = verdict {
                for places in [listed.within, listed.mayUse, listed.mayUseInTestsOrDebugCode] {
                    named.formUnion(places.map(\.path))
                }
            }
        }
        for raises in [verdicts.directives] + verdicts.ignored.values {
            for (place, value) in raises.shipping.merging(raises.anywhere, uniquingKeysWith: { $1 }) {
                named.insert(place.path)
                named.formUnion((value.clauses ?? []).map(\.path))
            }
        }
        named.formUnion((Array(verdicts.ignored.keys) + verdicts.exempted.keys).map(\.place.path))
        let raisedNeeds = [verdicts.directives.needs] + verdicts.ignored.values.map(\.needs) + verdicts.exempted.values
        func name<Unshown>(_ needs: [PathPosition: Need<Unshown>]) {
            for (place, need) in needs {
                named.insert(place.path)
                if case .undecided(_, let clauses) = need {
                    named.formUnion(clauses.map(\.path))
                }
            }
        }
        for needs in [verdicts.needs] + raisedNeeds {
            name(needs.parameters)
            name(needs.imports)
        }
        for (place, keyword) in verdicts.publicKeywords.judged {
            named.insert(place.path)
            named.formUnion(keyword.declarations.map(\.path))
        }
        for keeping in [
            verdicts.publicKeywords.rules, verdicts.declarationRules.shipping, verdicts.declarationRules.anywhere,
        ] {
            for (once, kept) in keeping.rules {
                named.formUnion(once.union(kept).map(\.path))
            }
            for (clauses, kept) in keeping.untilCompiled {
                named.formUnion(clauses.union(kept).map(\.path))
            }
        }
        for (site, covered) in verdicts.publicKeywords.ignored {
            named.insert(site.place.path)
            named.formUnion(covered.map(\.path))
        }
        named.formUnion(verdicts.notes.map(\.path))
        named.formUnion(verdicts.uncompiledSwiftFiles)
        let paths = named.sorted()
        let indices = Dictionary(uniqueKeysWithValues: paths.enumerated().map { ($1, $0) })
        func at(_ place: PathPosition) -> At {
            At(path: indices[place.path]!, place.position, compilerWritten: place.compilerWritten)
        }
        func sorted(_ places: some Sequence<PathPosition>) -> Distinct<At> {
            Distinct(Set(places.lazy.map(at)))
        }
        func needs<List: NeedListing>(_ needs: [PathPosition: Need<List.Unshown>]) -> List {
            var result = List()
            for (place, need) in needs.sorted(by: { $0.key < $1.key }) {
                switch need {
                case .needed: result.needed.append(at(place))
                case .notJudged: result.notJudged.append(at(place))
                case .unneeded(let subject): result.unneeded.append(Subject(at: at(place), subject: subject))
                case .undecided(let subject, let clauses):
                    result.undecided.append(Undecided(at: at(place), by: NonEmpty(sorted(clauses))!, subject: subject))
                case .unshown(let subject, let unshown):
                    result.unshownNeeds.append((Subject(at: at(place), subject: subject), unshown))
                }
            }
            return result
        }

        func values(_ values: [PathPosition: Aliveness<PathPosition>]) -> Values {
            var result = Values()
            for (place, value) in values.sorted(by: { $0.key < $1.key }) {
                switch value {
                case .dead: break
                case .alive: result.alive.append(at(place))
                case .undecided(let clauses):
                    result.undecided.append(UndecidedPlace(at: at(place), by: NonEmpty(sorted(clauses))!))
                }
            }
            return result
        }
        func raised(_ raises: Raises) -> Raised {
            Raised(
                shipping: values(raises.shipping), anywhere: values(raises.anywhere),
                parameters: needs(raises.needs.parameters), imports: needs(raises.needs.imports))
        }

        self.format = format
        self.version = version
        files = paths.map { File(path: $0, digest: verdicts.digests[$0]?.hex) }
        compiledClauses = sorted(verdicts.compiledClauses)
        declarations = Declarations(
            keeping: DeclarationKeeping(
                shipping: Keeping.written(verdicts.declarationRules.shipping, naming: [], at: at).keeping,
                anywhere: Keeping.written(verdicts.declarationRules.anywhere, naming: [], at: at).keeping))
        for (place, verdict) in verdicts.declarations.sorted(by: { $0.key < $1.key }) {
            switch verdict {
            case .used:
                declarations.used.append(at(place))
            case .usedTestOrDebugCode:
                declarations.usedTestOrDebugCode.append(at(place))
            case .listed(let listed):
                declarations.listed.append(
                    Listed(
                        at: at(place), use: listed.use.name, subject: listed.subject, within: sorted(listed.within),
                        mayUse: sorted(listed.mayUse), mayUseInTestsOrDebugCode: sorted(listed.mayUseInTestsOrDebugCode)
                    ))
            }
        }
        parameters = needs(verdicts.needs.parameters)
        imports = needs(verdicts.needs.imports)
        directives = raised(verdicts.directives)
        ignored = verdicts.ignored.sorted { $0.key < $1.key }.map { site, raises in
            IgnoreRaises(at: at(site.place), subject: site.subject, raises: raised(raises))
        }
        exempted = verdicts.exempted.sorted { $0.key < $1.key }.map { site, raised in
            Exempted(
                at: at(site.place), subject: site.subject, parameters: needs(raised.parameters),
                imports: needs(raised.imports))
        }
        let keywords = Keeping.written(
            verdicts.publicKeywords.rules,
            naming: Set(verdicts.publicKeywords.judged.keys).union(verdicts.publicKeywords.ignored.values.joined()),
            at: at)
        publicKeywords = Keywords(keeping: keywords.keeping)
        publicKeywords.judged = verdicts.publicKeywords.judged.sorted { $0.key < $1.key }.map { place, keyword in
            Keyword(at: keywords.index[place]!, subject: keyword.subject, declarations: sorted(keyword.declarations))
        }
        publicKeywords.ignored = verdicts.publicKeywords.ignored.sorted { $0.key < $1.key }.compactMap {
            site, covered in
            keywords.numbered(covered).map { Ignored(at: at(site.place), subject: site.subject, keep: $0) }
        }
        notes = verdicts.notes.sorted().map { note in
            let (line, column): (Int?, Int?) =
                switch note.place {
                case .file: (nil, nil)
                case .line(let line): (line, nil)
                case .position(let line, let column): (line, column)
                }
            return WrittenNote(
                kind: note.kind.name, path: UInt32(indices[note.path]!), line: line.map(UInt32.init),
                column: column.map(UInt32.init), subject: note.subject)
        }
        testModules = verdicts.testModules
        uncompiledSwiftFiles = Distinct(Set(verdicts.uncompiledSwiftFiles.map { UInt32(indices[$0]!) }))
    }

    func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Encoding fails only for a value JSON cannot hold, as a non-finite number; a file holds none.
        return try! encoder.encode(self)
    }

    /// - Throws: `MalformedVerdicts` when the table holds a path twice or a digest that is not one, a place names a
    ///   path the table does not hold, one thing has two verdicts, an index names no place of its rules, a place kept
    ///   whatever else is is among the other places of its rules, two rules start from one set or keep until one set
    ///   is compiled, or a declaration's use or a note's kind or place is none a scan writes.
    func verdicts() throws -> Verdicts {
        func path(_ index: UInt32) throws -> String {
            guard index < files.count else {
                throw MalformedVerdicts(reason: "no path has the index \(index)")
            }
            return files[Int(index)].path
        }
        func place(_ at: At) throws -> PathPosition {
            PathPosition(
                path: try path(at.path), Position(line: Int(at.line), column: Int(at.column)),
                compilerWritten: at.compilerWritten)
        }
        func places(_ ats: Distinct<At>) throws -> Set<PathPosition> {
            Set(try ats.elements.map(place))
        }
        func insert<Key, Value>(_ value: Value, at key: Key, into dictionary: inout [Key: Value]) throws {
            guard dictionary.updateValue(value, forKey: key) == nil else {
                throw MalformedVerdicts(reason: "two verdicts on \(key)")
            }
        }
        func needs<List: NeedListing>(_ written: List) throws -> [PathPosition: Need<List.Unshown>] {
            var needs: [PathPosition: Need<List.Unshown>] = [:]
            for at in written.needed {
                try insert(.needed, at: try place(at), into: &needs)
            }
            for at in written.notJudged {
                try insert(.notJudged, at: try place(at), into: &needs)
            }
            for unneeded in written.unneeded {
                try insert(.unneeded(unneeded.subject), at: try place(unneeded.at), into: &needs)
            }
            for undecided in written.undecided {
                try insert(
                    .undecided(subject: undecided.subject, by: try places(undecided.by.distinct)),
                    at: try place(undecided.at), into: &needs)
            }
            for (unshown, mark) in written.unshownNeeds {
                try insert(.unshown(unshown.subject, mark), at: try place(unshown.at), into: &needs)
            }
            return needs
        }
        func raises(_ written: Raised) throws -> Raises {
            func values(_ written: Values) throws -> [PathPosition: Aliveness<PathPosition>] {
                var values: [PathPosition: Aliveness<PathPosition>] = [:]
                for at in written.alive {
                    try insert(.alive, at: try place(at), into: &values)
                }
                for undecided in written.undecided {
                    try insert(
                        .undecided(by: try places(undecided.by.distinct)), at: try place(undecided.at), into: &values)
                }
                return values
            }
            return Raises(
                shipping: try values(written.shipping), anywhere: try values(written.anywhere),
                needs: Needs(parameters: try needs(written.parameters), imports: try needs(written.imports)))
        }

        var digests: [String: ContentDigest] = [:]
        var paths = Set<String>()
        for file in files {
            guard paths.insert(file.path).inserted else {
                throw MalformedVerdicts(reason: "the table holds \(file.path) twice")
            }
            if let hex = file.digest {
                guard hex.count == 16, let value = UInt64(hex, radix: 16) else {
                    throw MalformedVerdicts(reason: "\(hex) is not a digest")
                }
                digests[file.path] = ContentDigest(value: value)
            }
        }
        var declarations: [PathPosition: DeclarationVerdict] = [:]
        for at in self.declarations.used {
            try insert(.used, at: try place(at), into: &declarations)
        }
        for at in self.declarations.usedTestOrDebugCode {
            try insert(.usedTestOrDebugCode, at: try place(at), into: &declarations)
        }
        for listed in self.declarations.listed {
            guard let use = DeclarationVerdict.Use.allCases.first(where: { $0.name == listed.use }) else {
                throw MalformedVerdicts(reason: "no declaration verdict is \(listed.use)")
            }
            try insert(
                .listed(
                    use, mayUse: try places(listed.mayUse),
                    mayUseInTestsOrDebugCode: try places(listed.mayUseInTestsOrDebugCode), subject: listed.subject,
                    within: try places(listed.within)),
                at: try place(listed.at), into: &declarations)
        }
        let keywords = try publicKeywords.keeping.read(place: place)
        var judged: [PathPosition: PublicKeyword] = [:]
        for written in publicKeywords.judged {
            try insert(
                PublicKeyword(subject: written.subject, declarations: try places(written.declarations)),
                at: try keywords.place(at: written.at), into: &judged)
        }
        var ignoredKeywords: [IgnoreSite: Set<PathPosition>] = [:]
        for written in publicKeywords.ignored {
            try insert(
                try keywords.places(at: written.keep),
                at: IgnoreSite(place: try place(written.at), subject: written.subject), into: &ignoredKeywords)
        }
        var ignored: [IgnoreSite: Raises] = [:]
        for written in self.ignored {
            try insert(
                try raises(written.raises), at: IgnoreSite(place: try place(written.at), subject: written.subject),
                into: &ignored)
        }
        var exempted: [IgnoreSite: Needs] = [:]
        for written in self.exempted {
            try insert(
                Needs(parameters: try needs(written.parameters), imports: try needs(written.imports)),
                at: IgnoreSite(place: try place(written.at), subject: written.subject), into: &exempted)
        }
        let notes = try self.notes.map { note in
            guard let kind = Note.Kind.allCases.first(where: { $0.name == note.kind }) else {
                throw MalformedVerdicts(reason: "no note is of the kind \(note.kind)")
            }
            let place: Finding.Place
            switch (note.line, note.column) {
            case (nil, nil): place = .file
            case (let line?, nil): place = .line(Int(line))
            case (let line?, let column?): place = .position(line: Int(line), column: Int(column))
            case (nil, _?): throw MalformedVerdicts(reason: "a note has a column and no line")
            }
            return Note(kind: kind, path: try path(note.path), place: place, subject: note.subject)
        }
        return Verdicts(
            digests: digests, compiledClauses: try places(compiledClauses), declarations: declarations,
            declarationRules: DeclarationRules(
                shipping: try self.declarations.keeping.shipping.read(place: place).rules,
                anywhere: try self.declarations.keeping.anywhere.read(place: place).rules),
            needs: Needs(parameters: try needs(parameters), imports: try needs(imports)),
            directives: try raises(directives), ignored: ignored, exempted: exempted,
            publicKeywords: PublicKeywords(judged: judged, rules: keywords.rules, ignored: ignoredKeywords),
            notes: Set(notes), testModules: testModules,
            uncompiledSwiftFiles: Set(try uncompiledSwiftFiles.elements.map(path)))
    }
}

/// What each parameter, or each import, needs, as a file holds it.
private protocol NeedListing: Codable {
    /// What an unshown need holds: `Never` where none can be unshown.
    associatedtype Unshown: Hashable & Sendable

    init()
    var needed: [VerdictFile.At] { get set }
    var notJudged: [VerdictFile.At] { get set }
    var unneeded: [VerdictFile.Subject] { get set }
    var undecided: [VerdictFile.Undecided] { get set }
    /// The unshown needs, each with what it holds.
    var unshownNeeds: [(VerdictFile.Subject, Unshown)] { get set }
}

fileprivate extension VerdictFile.Keeping {
    /// Rules as a file holds them, with the index each place but those kept whatever else is takes in `places`.
    struct Written {
        let keeping: VerdictFile.Keeping
        let index: [PathPosition: UInt32]

        /// The indices of `places`, none of them kept whatever else is; `nil` for none.
        func numbered(_ places: Set<PathPosition>) -> NonEmpty<UInt32>? {
            NonEmpty(Distinct(Set(places.lazy.map { index[$0]! })))
        }
    }

    /// `rules` as a file holds them, with `naming`, the places its other lists name by index, among `places`.
    static func written(
        _ rules: KeepRules, naming: Set<PathPosition>, at: (PathPosition) -> VerdictFile.At
    ) -> Written {
        var named = naming
        for (once, kept) in rules.rules where !once.isEmpty {
            named.formUnion(once.union(kept))
        }
        named.formUnion(rules.untilCompiled.values.joined())
        let ordered = named.sorted()
        let index = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1, UInt32($0)) })
        var keeping = VerdictFile.Keeping(
            kept: Distinct(Set(rules.always.map(at))), places: Distinct(Set(ordered.map(at))))
        let written = Written(keeping: keeping, index: index)
        // A rule that waits on nothing is in `kept`, and one that keeps nothing, like a keep until no clause is
        // compiled, holds whatever is kept.
        keeping.rules = rules.rules
            .compactMap { once, kept in
                guard let once = written.numbered(once), let kept = written.numbered(kept) else {
                    return nil
                }
                return VerdictFile.Rule(once: once, keep: kept)
            }
            .sorted { $0.once.elements.lexicographicallyPrecedes($1.once.elements) }
        keeping.untilCompiled = rules.untilCompiled
            .compactMap { clauses, kept in
                guard let clauses = NonEmpty(Distinct(Set(clauses.map(at)))), let kept = written.numbered(kept) else {
                    return nil
                }
                return VerdictFile.UntilCompiled(by: clauses, keep: kept)
            }
            .sorted { $0.by.elements.lexicographicallyPrecedes($1.by.elements) }
        return Written(keeping: keeping, index: index)
    }

    /// The rules a file holds, with the places its other lists name by index.
    struct Read {
        let rules: KeepRules
        private let places: [PathPosition]

        fileprivate init(rules: KeepRules, places: [PathPosition]) {
            self.rules = rules
            self.places = places
        }

        func place(at index: UInt32) throws -> PathPosition {
            guard index < places.count else {
                throw MalformedVerdicts(reason: "no place of the rules has the index \(index)")
            }
            return places[Int(index)]
        }

        func places(at indices: NonEmpty<UInt32>) throws -> Set<PathPosition> {
            Set(try indices.elements.map(place(at:)))
        }
    }

    /// - Throws: `MalformedVerdicts` when an index names no place, a place kept whatever else is is among the others,
    ///   or two rules start from one set or keep until one set is compiled.
    func read(place: (VerdictFile.At) throws -> PathPosition) throws -> Read {
        let indexed = try places.elements.map(place)
        let kept = Set(try self.kept.elements.map(place))
        if let both = indexed.first(where: kept.contains) {
            throw MalformedVerdicts(reason: "the place \(both) is kept whatever else is, and judged or ruled on")
        }
        let read = Read(rules: KeepRules(), places: indexed)
        var rules: [Set<PathPosition>: Set<PathPosition>] = kept.isEmpty ? [:] : [[]: kept]
        for rule in self.rules {
            let once = try read.places(at: rule.once)
            guard rules.updateValue(try read.places(at: rule.keep), forKey: once) == nil else {
                throw MalformedVerdicts(reason: "two rules apply once \(once.sorted()) are kept")
            }
        }
        var untilCompiled: [Set<PathPosition>: Set<PathPosition>] = [:]
        for until in self.untilCompiled {
            let clauses = Set(try until.by.elements.map(place))
            guard untilCompiled.updateValue(try read.places(at: until.keep), forKey: clauses) == nil else {
                throw MalformedVerdicts(reason: "two rules apply until \(clauses.sorted()) are compiled")
            }
        }
        return Read(rules: KeepRules(rules: rules, untilCompiled: untilCompiled), places: indexed)
    }
}

/// A set as a file lists it: in increasing order, each element once.
private struct Distinct<Element: Codable & Hashable & Comparable>: Codable {
    let elements: [Element]

    init(_ elements: Set<Element>) {
        self.elements = elements.sorted()
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        elements = try container.decode([Element].self)
        var seen = Set<Element>()
        if let repeated = elements.first(where: { !seen.insert($0).inserted }) {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "it lists \(repeated) twice")
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(elements)
    }
}

/// A set that holds something, as a file lists it.
private struct NonEmpty<Element: Codable & Hashable & Comparable>: Codable {
    let distinct: Distinct<Element>

    var elements: [Element] {
        distinct.elements
    }

    init?(_ distinct: Distinct<Element>) {
        guard !distinct.elements.isEmpty else {
            return nil
        }
        self.distinct = distinct
    }

    init(from decoder: any Decoder) throws {
        distinct = try Distinct(from: decoder)
        guard !distinct.elements.isEmpty else {
            throw DecodingError.dataCorruptedError(
                in: try decoder.singleValueContainer(), debugDescription: "it lists nothing")
        }
    }

    func encode(to encoder: any Encoder) throws {
        try distinct.encode(to: encoder)
    }
}

extension DeclarationVerdict.Use {
    /// What a verdict file calls the use.
    fileprivate var name: String {
        switch self {
        case .unused: "unused"
        case .usedOnlyByTestsOrDebugCode: "usedOnlyByTestsOrDebugCode"
        case .unusedTestOrDebugCode: "unusedTestOrDebugCode"
        case .usedTestOrDebugCode: "usedTestOrDebugCode"
        }
    }
}

extension Note.Kind {
    /// What a verdict file calls the kind.
    fileprivate var name: String {
        switch self {
        case .unattachedDirective: "unattachedDirective"
        case .malformedDirective: "malformedDirective"
        case .unreadableResource: "unreadableResource"
        case .unresolvedClassName: "unresolvedClassName"
        }
    }
}
