import SourceFacts

/// What one scan judged, everything it judged with its verdict, or what several scans of one checkout judged,
/// combined; the report is rendered from it.
///
/// A judged thing is identified by where its file writes it, which every build of the checkout spells alike: the
/// file's path relative to the root, and a line and column. A build that does not compile a thing has no verdict on it.
public struct Verdicts: Sendable, Equatable {
    /// Where each `#if` clause a build compiled starts.
    var compiledClauses: Set<PathPosition>
    /// Each declaration the report can list, at its name.
    var declarations: [PathPosition: DeclarationVerdict]
    /// Each named parameter of a function whose parameters a build judged, at its name.
    var parameters: [PathPosition: Need]
    /// Each import of a first-party file a build compiled, at its first token.
    var imports: [PathPosition: Need]
    /// Each ignore directive, and each name an `ignore:parameters` directive lists, that a build judged.
    var ignores: [IgnoreSite: IgnoreVerdict]
    /// The findings any build that reads their files makes: the malformed and unattached directives, the unreadable
    /// resource files and the unresolved class names in resource files.
    var notes: Set<Finding>
    /// The paths whose findings the report leaves out.
    var excluded: Set<Glob>

    /// What these verdicts and `other`'s show together: a thing either has a verdict on takes the verdict both give
    /// it, or the one that has one.
    public func combined(with other: Verdicts) -> Verdicts {
        Verdicts(
            compiledClauses: compiledClauses.union(other.compiledClauses),
            declarations: declarations.joined(with: other.declarations),
            parameters: parameters.joined(with: other.parameters),
            imports: imports.joined(with: other.imports),
            ignores: ignores.joined(with: other.ignores),
            notes: notes.union(other.notes),
            excluded: excluded.union(other.excluded))
    }

    /// What the report lists, sorted by kind, path, line, column and subject: a declaration in the section its verdict
    /// puts it in, unless a type it is a member of is in the same section, as that stands for it.
    public var findings: [Finding] {
        let sections = declarations.compactMapValues { $0.section(given: compiledClauses) }
        var findings = Array(notes)
        for (place, kind) in sections {
            guard case .listed(let listed) = declarations[place]!,
                !listed.within.contains(where: { sections[$0] == kind })
            else {
                continue
            }
            findings.append(Finding(kind, at: place, subject: listed.subject))
        }
        for (kind, needs) in [(Finding.Kind.unusedParameter, parameters), (.unusedImport, imports)] {
            for (place, need) in needs {
                if case .unneeded(let subject) = need {
                    findings.append(Finding(kind, at: place, subject: subject))
                }
            }
        }
        for (site, verdict) in ignores where verdict == .superfluous {
            findings.append(Finding(.superfluousIgnore, at: site.place, subject: site.subject))
        }
        return findings.filter { finding in !excluded.contains { $0.matches(finding.path) } }.sorted()
    }

    /// What `swiffery scan` and `swiffery combine` print: a section for each kind of finding.
    public var report: String {
        let findings = findings
        return Finding.Kind.allCases.map { kind in
            "\(kind.title):\n" + findings.filter { $0.kind == kind }.map { "\($0)\n" }.joined()
        }.joined(separator: "\n")
    }
}

/// Where in a first-party file something is written: its path relative to the root, its components joined by `/`,
/// and a position.
struct PathPosition: Hashable, Comparable, Sendable {
    let path: String
    let position: Position

    init(path: String, _ position: Position) {
        self.path = path
        self.position = position
    }

    static func < (lhs: PathPosition, rhs: PathPosition) -> Bool {
        (lhs.path, lhs.position) < (rhs.path, rhs.position)
    }
}

/// A verdict that combines with another build's verdict on the same thing.
protocol Joinable: Equatable {
    /// The verdict this one and `other` give together; the same whichever is first, and when they are the same.
    func joined(with other: Self) -> Self
}

extension Dictionary where Value: Joinable {
    fileprivate func joined(with other: Self) -> Self {
        merging(other) { $0.joined(with: $1) }
    }
}

/// What a build's code shows of a declaration.
enum DeclarationVerdict: Joinable, Hashable, Sendable {
    /// Production code the build compiled uses it in a build without `DEBUG`; any other code, in the build.
    case used
    case listed(Listed)

    /// What the report can list of a declaration that is not used.
    struct Listed: Hashable, Sendable {
        let use: Use
        /// Where each clause no build compiled starts whose code may use it: in what a build without `DEBUG` ships,
        /// for production code, and at all, for any other.
        let mayUse: Set<PathPosition>
        /// Where each other clause no build compiled starts whose code may use it, only in tests or debug-only code,
        /// which matters while `use` is `unused`.
        let mayUseInTestsOrDebugCode: Set<PathPosition>
        /// The declaration's kind and name, as `instance method 'reset()'`.
        let subject: String
        /// Where the types it is a member of, directly or not, are declared.
        let within: Set<PathPosition>

        init(
            use: Use, mayUse: Set<PathPosition>, mayUseInTestsOrDebugCode: Set<PathPosition>, subject: String,
            within: Set<PathPosition>
        ) {
            self.use = use
            self.mayUse = mayUse
            self.mayUseInTestsOrDebugCode = mayUseInTestsOrDebugCode.subtracting(mayUse)
            self.subject = subject
            self.within = within
        }
    }

    /// What the code builds compiled shows, in increasing order.
    enum Use: Comparable, CaseIterable, Sendable {
        case unused
        case usedOnlyByTestsOrDebugCode
    }

    static func listed(
        _ use: Use, mayUse: Set<PathPosition>, mayUseInTestsOrDebugCode: Set<PathPosition>, subject: String,
        within: Set<PathPosition>
    ) -> DeclarationVerdict {
        .listed(
            Listed(
                use: use, mayUse: mayUse, mayUseInTestsOrDebugCode: mayUseInTestsOrDebugCode, subject: subject,
                within: within))
    }

    func joined(with other: DeclarationVerdict) -> DeclarationVerdict {
        guard case .listed(let first) = self, case .listed(let second) = other else {
            return .used
        }
        return .listed(
            max(first.use, second.use), mayUse: first.mayUse.union(second.mayUse),
            mayUseInTestsOrDebugCode: first.mayUseInTestsOrDebugCode.union(second.mayUseInTestsOrDebugCode),
            subject: min(first.subject, second.subject), within: first.within.union(second.within))
    }

    /// The report's section for it when the builds compiled the clauses `compiled` holds: none for a used one;
    /// undecided while a clause whose code may raise its use is not among them.
    func section(given compiled: Set<PathPosition>) -> Finding.Kind? {
        guard case .listed(let listed) = self else {
            return nil
        }
        switch listed.use {
        case .usedOnlyByTestsOrDebugCode:
            return listed.mayUse.isSubset(of: compiled) ? .usedOnlyByTestsOrDebugCode : .undecided
        case .unused:
            return listed.mayUse.union(listed.mayUseInTestsOrDebugCode).isSubset(of: compiled) ? .unused : .undecided
        }
    }
}

/// Whether a parameter or an import can go, by what a build compiled.
enum Need: Joinable, Hashable, Sendable {
    /// Nothing the build compiled needs it: the report lists it, as its subject says, as `import of 'Library'`.
    case unneeded(String)
    /// The build cannot show that nothing needs it.
    case notJudged
    case needed

    func joined(with other: Need) -> Need {
        switch (self, other) {
        case (.needed, _), (_, .needed): .needed
        case (.notJudged, _), (_, .notJudged): .notJudged
        case (.unneeded(let first), .unneeded(let second)): .unneeded(min(first, second))
        }
    }
}

/// An ignore directive, or one name an `ignore:parameters` directive lists, as the finding that reports it.
struct IgnoreSite: Hashable, Comparable, Sendable {
    /// Where the directive's comment is.
    let place: PathPosition
    /// The directive as written, or `parameter 'name' in` and the directive.
    let subject: String

    static func < (lhs: IgnoreSite, rhs: IgnoreSite) -> Bool {
        (lhs.place, lhs.subject) < (rhs.place, rhs.subject)
    }
}

/// Whether an ignore directive changes what a build reports.
enum IgnoreVerdict: Joinable, Hashable, Sendable {
    /// Without it, and with every other superfluous one, the build's report is the same.
    case superfluous
    case needed

    func joined(with other: IgnoreVerdict) -> IgnoreVerdict {
        self == .superfluous && other == .superfluous ? .superfluous : .needed
    }
}

/// Something a report lists, at the place in a file where it is written.
public struct Finding: Hashable, Sendable, Comparable, CustomStringConvertible {
    public enum Kind: Sendable, Hashable, Comparable, CaseIterable {
        /// A declaration nothing uses.
        case unused
        /// A declaration a release build may compile that, of the code the builds compiled, only tests or code a
        /// release build leaves out use.
        case usedOnlyByTestsOrDebugCode
        /// A declaration with no verdict: no code the builds compiled uses it in the build the verdict is about, and
        /// code they did not compile may, as that code names it, or names a declaration that uses it.
        case undecided
        /// A parameter its function's body does not use.
        case unusedParameter
        /// An import of a first-party module the file does not need.
        case unusedImport
        /// An ignore directive on compiled code that changes no other finding when it is the only one, or an
        /// `ignore:parameters` name whose parameter its function's body uses or an exemption covers.
        case superfluousIgnore
        /// A directive written where nothing takes it.
        case unattachedDirective
        /// A comment beginning `// swiffery:` that spells no directive, or an `ignore:parameters` naming a parameter
        /// the declaration it is on lacks.
        case malformedDirective
        /// A first-party resource file that cannot be read or parsed, or a directory under the root that cannot be
        /// listed.
        case unreadableResource
        /// A class name in a resource file that no declaration is matched to: only a build can resolve it, the runtime
        /// finds no class by it, or it is a mangled name the scan does not decode.
        case unresolvedClassName

        /// The title of the report's section.
        var title: String {
            switch self {
            case .unused: "Unused"
            case .usedOnlyByTestsOrDebugCode: "Used only by tests or debug-only code"
            case .undecided: "Undecided, as code this build did not compile may use them"
            case .unusedParameter: "Unused parameters"
            case .unusedImport: "Unused imports"
            case .superfluousIgnore: "Superfluous ignores"
            case .unattachedDirective: "Unattached directives"
            case .malformedDirective: "Malformed directives"
            case .unreadableResource: "Unreadable resource files"
            case .unresolvedClassName: "Unresolved class names in resource files"
            }
        }
    }

    /// Where in its file a finding is, as precisely as what it reports is known; cases in the order they sort.
    public enum Place: Hashable, Sendable, Comparable {
        /// The whole file: one that cannot be read, or a value in a format without lines.
        case file
        /// A line in a resource file, whose reader gives no column.
        case line(Int)
        /// A declaration's name, or a directive's comment.
        case position(line: Int, column: Int)
    }

    public let kind: Kind
    /// The file's path relative to the root, its components joined by `/`.
    public let path: String
    public let place: Place
    /// What is there: a declaration's kind and name, as `instance method 'reset()'`, an import's module, as
    /// `import of 'Foundation'`, a directive or a class name as written, or why a resource file cannot be read.
    public let subject: String

    public var description: String {
        switch place {
        case .file: "\(path): \(subject)"
        case .line(let line): "\(path):\(line): \(subject)"
        case .position(let line, let column): "\(path):\(line):\(column): \(subject)"
        }
    }

    public static func < (lhs: Finding, rhs: Finding) -> Bool {
        (lhs.kind, lhs.path, lhs.place, lhs.subject) < (rhs.kind, rhs.path, rhs.place, rhs.subject)
    }
}

extension Finding {
    init(_ kind: Kind, at place: PathPosition, subject: String) {
        self.init(
            kind: kind, path: place.path, place: .position(line: place.position.line, column: place.position.column),
            subject: subject)
    }
}
