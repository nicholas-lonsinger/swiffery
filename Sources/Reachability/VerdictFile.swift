import Foundation
import SourceFacts

extension Verdicts {
    /// The name of the format verdict files are written in: it names the encoding of every verdict a file can hold, so
    /// two builds of swiffery that write any verdict differently name different formats.
    static let format: String = {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in VerdictFile(specimen, format: "").encoded() {
            hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3
        }
        let digits = String(hash, radix: 16)
        return "swiffery-verdicts-" + String(repeating: "0", count: 16 - digits.count) + digits
    }()

    /// Verdicts holding every verdict, place and kind of note a file can hold.
    private static let specimen: Verdicts = {
        var line = 0
        func place() -> PathPosition {
            line += 1
            return PathPosition(path: "a/b.swift", Position(line: line, column: 2))
        }
        let declarations =
            [DeclarationVerdict.used]
            + DeclarationVerdict.Use.allCases.map {
                .listed($0, mayUse: [place()], mayUseInTestsOrDebugCode: [place()], subject: "s", within: [place()])
            }
        let needs: [Need] = [.unneeded("s"), .notJudged, .needed]
        let ignores: [IgnoreVerdict] = [.superfluous, .needed]
        let places: [Finding.Place] = [.file, .line(1), .position(line: 1, column: 2)]
        return Verdicts(
            compiledClauses: [place()],
            declarations: Dictionary(uniqueKeysWithValues: declarations.map { (place(), $0) }),
            parameters: Dictionary(uniqueKeysWithValues: needs.map { (place(), $0) }),
            imports: Dictionary(uniqueKeysWithValues: needs.map { (place(), $0) }),
            ignores: Dictionary(uniqueKeysWithValues: ignores.map { (IgnoreSite(place: place(), subject: "s"), $0) }),
            notes: Set(
                Finding.Kind.allCases.flatMap { kind in
                    places.map { Finding(kind: kind, path: "a/b.swift", place: $0, subject: "s") }
                }),
            excluded: [Glob(relativePattern: "a/**")])
    }()

    /// Writes the verdicts to the file at `path`, as JSON naming `format`; equal verdicts write the same bytes.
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
    /// - Throws: `VerdictFileError` when the file cannot be read, is not a verdict file, or is one of another format.
    public init(readingFrom path: String) throws {
        let data: Data
        do {
            data = try Data(contentsOf: URL(fileURLWithPath: path))
        } catch {
            throw VerdictFileError("cannot read the verdict file \(path): \(error.localizedDescription)")
        }
        try self.init(decoding: data, from: path)
    }

    func encoded() -> Data {
        VerdictFile(self, format: Self.format).encoded()
    }

    /// - Parameter path: What error messages call the file.
    init(decoding data: Data, from path: String) throws {
        struct Header: Decodable {
            let format: String
        }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data) else {
            throw VerdictFileError("\(path) is not a verdict file: it names no format")
        }
        guard header.format == Self.format else {
            throw VerdictFileError(
                "\(path) holds verdicts in the format \(header.format), and this swiffery reads \(Self.format): scan "
                    + "again with this swiffery")
        }
        do {
            self = try decoder.decode(VerdictFile.self, from: data).verdicts()
        } catch {
            throw VerdictFileError("\(path) is not a verdict file of its format: \(error)")
        }
    }
}

/// A verdict file that could not be read or written, and why.
public struct VerdictFileError: Error, CustomStringConvertible {
    public let description: String

    init(_ description: String) {
        self.description = description
    }
}

/// Verdicts as a file holds them: each path once, in a table, and every list sorted.
private struct VerdictFile: Codable {
    var format: String
    /// Every path a place names, sorted.
    var paths: [String]
    var excluded: [String]
    var compiledClauses: [At]
    var declarations: Declarations
    var parameters: Needs
    var imports: Needs
    var ignores: Ignores
    var notes: [Note]

    /// A place, written `[path, line, column]` with the path by index in `paths`.
    struct At: Codable {
        let path: Int
        let line: Int
        let column: Int

        init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            path = try container.decode(Int.self)
            line = try container.decode(Int.self)
            column = try container.decode(Int.self)
            guard container.isAtEnd else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "a place holds three numbers")
            }
        }

        init(path: Int, line: Int, column: Int) {
            self.path = path
            self.line = line
            self.column = column
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            try container.encode(path)
            try container.encode(line)
            try container.encode(column)
        }
    }

    struct Declarations: Codable {
        var used: [At]
        var usedOnlyByTestsOrDebugCode: [Listed]
        var unused: [Listed]
    }

    struct Listed: Codable {
        var at: At
        var subject: String
        var within: [At]
        var mayUse: [At]
        var mayUseInTestsOrDebugCode: [At]
    }

    struct Needs: Codable {
        var needed: [At]
        var notJudged: [At]
        var unneeded: [Subject]
    }

    struct Ignores: Codable {
        var needed: [Subject]
        var superfluous: [Subject]
    }

    struct Subject: Codable {
        var at: At
        var subject: String
    }

    /// A finding, with its line and column where its place has them.
    struct Note: Codable {
        var kind: String
        var path: Int
        var line: Int?
        var column: Int?
        var subject: String
    }

    init(_ verdicts: Verdicts, format: String) {
        let paths = Set(
            verdicts.compiledClauses.map(\.path) + verdicts.declarations.flatMap { place, verdict in
                [place.path] + verdict.referencedPlaces.map(\.path)
            } + verdicts.parameters.keys.map(\.path) + verdicts.imports.keys.map(\.path)
                + verdicts.ignores.keys.map(\.place.path) + verdicts.notes.map(\.path)
        ).sorted()
        let indices = Dictionary(uniqueKeysWithValues: paths.enumerated().map { ($1, $0) })
        func at(_ place: PathPosition) -> At {
            At(path: indices[place.path]!, line: place.position.line, column: place.position.column)
        }
        func sorted(_ places: some Sequence<PathPosition>) -> [At] {
            places.sorted().map(at)
        }
        func needs(_ needs: [PathPosition: Need]) -> Needs {
            var result = Needs(needed: [], notJudged: [], unneeded: [])
            for (place, need) in needs.sorted(by: { $0.key < $1.key }) {
                switch need {
                case .needed: result.needed.append(at(place))
                case .notJudged: result.notJudged.append(at(place))
                case .unneeded(let subject): result.unneeded.append(Subject(at: at(place), subject: subject))
                }
            }
            return result
        }

        self.format = format
        self.paths = paths
        excluded = verdicts.excluded.map(\.relativePattern).sorted()
        compiledClauses = sorted(verdicts.compiledClauses)
        declarations = Declarations(used: [], usedOnlyByTestsOrDebugCode: [], unused: [])
        for (place, verdict) in verdicts.declarations.sorted(by: { $0.key < $1.key }) {
            guard case .listed(let listed) = verdict else {
                declarations.used.append(at(place))
                continue
            }
            let written = Listed(
                at: at(place), subject: listed.subject, within: sorted(listed.within), mayUse: sorted(listed.mayUse),
                mayUseInTestsOrDebugCode: sorted(listed.mayUseInTestsOrDebugCode))
            switch listed.use {
            case .usedOnlyByTestsOrDebugCode: declarations.usedOnlyByTestsOrDebugCode.append(written)
            case .unused: declarations.unused.append(written)
            }
        }
        parameters = needs(verdicts.parameters)
        imports = needs(verdicts.imports)
        ignores = Ignores(needed: [], superfluous: [])
        for (site, verdict) in verdicts.ignores.sorted(by: { $0.key < $1.key }) {
            let written = Subject(at: at(site.place), subject: site.subject)
            switch verdict {
            case .needed: ignores.needed.append(written)
            case .superfluous: ignores.superfluous.append(written)
            }
        }
        notes = verdicts.notes.sorted().map { finding in
            let (line, column): (Int?, Int?) =
                switch finding.place {
                case .file: (nil, nil)
                case .line(let line): (line, nil)
                case .position(let line, let column): (line, column)
                }
            return Note(
                kind: finding.kind.name, path: indices[finding.path]!, line: line, column: column,
                subject: finding.subject)
        }
    }

    func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Encoding fails only for a value JSON cannot hold, as a non-finite number; a file holds none.
        return try! encoder.encode(self)
    }

    /// - Throws: `DecodingError` when a place names a path the table does not hold, or a note a kind or place no
    ///   finding has.
    func verdicts() throws -> Verdicts {
        func place(_ at: At) throws -> PathPosition {
            guard paths.indices.contains(at.path) else {
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(codingPath: [], debugDescription: "no path has the index \(at.path)"))
            }
            return PathPosition(path: paths[at.path], Position(line: at.line, column: at.column))
        }
        func places(_ ats: [At]) throws -> Set<PathPosition> {
            Set(try ats.map(place))
        }
        func needs(_ needs: Needs) throws -> [PathPosition: Need] {
            var result: [PathPosition: Need] = [:]
            for at in needs.needed {
                result[try place(at)] = .needed
            }
            for at in needs.notJudged {
                result[try place(at)] = .notJudged
            }
            for unneeded in needs.unneeded {
                result[try place(unneeded.at)] = .unneeded(unneeded.subject)
            }
            return result
        }

        var declarations: [PathPosition: DeclarationVerdict] = [:]
        for at in self.declarations.used {
            declarations[try place(at)] = .used
        }
        for (use, listed) in [
            (DeclarationVerdict.Use.usedOnlyByTestsOrDebugCode, self.declarations.usedOnlyByTestsOrDebugCode),
            (.unused, self.declarations.unused),
        ] {
            for written in listed {
                declarations[try place(written.at)] = .listed(
                    use, mayUse: try places(written.mayUse),
                    mayUseInTestsOrDebugCode: try places(written.mayUseInTestsOrDebugCode), subject: written.subject,
                    within: try places(written.within))
            }
        }
        var ignores: [IgnoreSite: IgnoreVerdict] = [:]
        let ignoreSites = [(IgnoreVerdict.needed, self.ignores.needed), (.superfluous, self.ignores.superfluous)]
        for (verdict, sites) in ignoreSites {
            for site in sites {
                ignores[IgnoreSite(place: try place(site.at), subject: site.subject)] = verdict
            }
        }
        let notes = try self.notes.map { note in
            guard let kind = Finding.Kind.allCases.first(where: { $0.name == note.kind }),
                paths.indices.contains(note.path)
            else {
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(codingPath: [], debugDescription: "a note of no kind or path: \(note)"))
            }
            let place: Finding.Place
            switch (note.line, note.column) {
            case (nil, nil): place = .file
            case (let line?, nil): place = .line(line)
            case (let line?, let column?): place = .position(line: line, column: column)
            case (nil, _?):
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(codingPath: [], debugDescription: "a note with a column and no line"))
            }
            return Finding(kind: kind, path: paths[note.path], place: place, subject: note.subject)
        }
        return Verdicts(
            compiledClauses: try places(compiledClauses), declarations: declarations,
            parameters: try needs(parameters), imports: try needs(imports), ignores: ignores, notes: Set(notes),
            excluded: Set(excluded.map(Glob.init(relativePattern:))))
    }
}

extension DeclarationVerdict {
    /// The places a verdict names besides its own.
    fileprivate var referencedPlaces: Set<PathPosition> {
        guard case .listed(let listed) = self else {
            return []
        }
        return listed.within.union(listed.mayUse).union(listed.mayUseInTestsOrDebugCode)
    }
}

extension Finding.Kind {
    /// What a verdict file calls the kind.
    fileprivate var name: String {
        switch self {
        case .unused: "unused"
        case .usedOnlyByTestsOrDebugCode: "usedOnlyByTestsOrDebugCode"
        case .undecided: "undecided"
        case .unusedParameter: "unusedParameter"
        case .unusedImport: "unusedImport"
        case .superfluousIgnore: "superfluousIgnore"
        case .unattachedDirective: "unattachedDirective"
        case .malformedDirective: "malformedDirective"
        case .unreadableResource: "unreadableResource"
        case .unresolvedClassName: "unresolvedClassName"
        }
    }
}
