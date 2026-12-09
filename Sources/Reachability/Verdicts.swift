import SourceFacts

/// What one scan judged, everything it judged with its verdict, or what several scans of one checkout judged,
/// combined; the report is rendered from it.
///
/// A judged thing is identified by where its file writes it, which every build of the checkout spells alike: the
/// file's path relative to the root, and a line and column. A build that does not compile a thing has no verdict on it.
public struct Verdicts: Sendable, Equatable {
    /// The digest of each first-party file the scans read whole, by path: the source files, and the resource files
    /// that could be read.
    var digests: [String: ContentDigest]
    /// Where each `#if` clause a build compiled starts.
    var compiledClauses: Set<PathPosition>
    /// Each declaration the report can list, at its name, as the builds show it with no directive.
    var declarations: [PathPosition: DeclarationVerdict]
    /// What keeps declarations alive besides what each build's verdicts show, with no directive.
    var declarationRules: DeclarationRules
    /// What the parameters and imports the builds judged need with no directive.
    var needs: Needs
    /// What the builds' `ignore` and `ignore:all` directives raise together.
    var directives: Raises
    /// What each `ignore` and `ignore:all` directive a build judged raises when it is the only directive.
    var ignored: [IgnoreSite: Raises]
    /// What each ignore directive on an import, and each name an `ignore:parameters` directive lists, that a build
    /// judged raises: its import is needed, and the parameters of its name that bodies do not use are not judged.
    var exempted: [IgnoreSite: Needs]
    var publicKeywords: PublicKeywords
    var notes: Set<Note>
    /// Each name a build was given as a test module, and whether one of the builds given it has a module so named.
    var testModules: [String: Bool]
    /// Each first-party Swift file a build found under the root and did not compile, as `SwiftFiles` gives them; one
    /// another build compiled is in `digests`, as every file a build compiled is.
    var uncompiledSwiftFiles: Set<String>

    /// What these verdicts and `other`'s show together: a thing either has a verdict on takes the verdict both give
    /// it, or the one that has one.
    ///
    /// - Throws: `ContentMismatch` when the two read a file at one path with different contents.
    public func combined(with other: Verdicts) throws(ContentMismatch) -> Verdicts {
        var digests = digests
        for (path, digest) in other.digests {
            if let own = digests.updateValue(digest, forKey: path), own != digest {
                throw ContentMismatch(path: path)
            }
        }
        return Verdicts(
            digests: digests,
            compiledClauses: compiledClauses.union(other.compiledClauses),
            declarations: declarations.joined(with: other.declarations),
            declarationRules: declarationRules.joined(with: other.declarationRules),
            needs: needs.joined(with: other.needs),
            directives: directives.joined(with: other.directives),
            ignored: ignored.joined(with: other.ignored),
            exempted: exempted.joined(with: other.exempted),
            publicKeywords: publicKeywords.joined(with: other.publicKeywords),
            notes: notes.union(other.notes),
            testModules: testModules.merging(other.testModules) { $0 || $1 },
            uncompiledSwiftFiles: uncompiledSwiftFiles.union(other.uncompiledSwiftFiles))
    }

    /// What the report lists, sorted by kind, path, line, column and subject: a declaration in the section what the
    /// builds' verdicts, directives and rules show of it puts it in, unless a type it is a member of is in the same
    /// section, as that stands for it.
    ///
    /// An `ignore` or `ignore:all` directive is superfluous when, were it the only directive, the report would list
    /// what it lists with none, and it would keep no `public` or `open` the report lists; an ignore directive on an
    /// import, or a name an `ignore:parameters` directive lists, when, with the `ignore` and `ignore:all` directives
    /// and no other, the report would list the same with it as without it.
    public func findings() -> [Finding] {
        let declarations = DeclarationValues(self.declarations, rules: declarationRules, given: compiledClauses)
        let sections = declarations.sections(raisedBy: directives)
        var findings = notes.map(\.finding)
        for path in uncompiledSwiftFiles where digests[path] == nil {
            findings.append(Finding(kind: .uncompiledFile, path: path, place: .file, subject: "Swift file"))
        }
        for (place, kind) in sections {
            guard case .listed(let listed) = self.declarations[place]!,
                !listed.within.contains(where: { sections[$0] == kind })
            else {
                continue
            }
            findings.append(Finding(kind, at: place, subject: listed.subject))
        }
        let ignoredNeeds = needs.joined(with: directives.needs)
        let reported = exempted.values.reduce(ignoredNeeds) { $0.joined(with: $1) }
        for (place, need) in reported.parameters {
            switch need.listing(given: compiledClauses) {
            case .unneeded(let subject): findings.append(Finding(.unusedParameter, at: place, subject: subject))
            case nil: break
            }
        }
        for (place, need) in reported.imports {
            switch need.listing(given: compiledClauses) {
            case .unneeded(let subject): findings.append(Finding(.unusedImport, at: place, subject: subject))
            case .unshown(let subject, _): findings.append(Finding(.undecidedImport, at: place, subject: subject))
            case nil: break
            }
        }
        let kept = publicKeywords.kept(
            whereUnused: Set(sections.lazy.filter { $0.value == .unused }.map(\.key)), given: compiledClauses)
        for (place, keyword) in publicKeywords.judged where !kept.keywords.contains(place) {
            findings.append(Finding(.redundantPublic, at: place, subject: keyword.subject))
        }
        let unignored = declarations.sections(raisedBy: Raises())
        for (site, raises) in ignored where !kept.keepingIgnores.contains(site) {
            if !declarations.changes(unignored, raisedBy: raises) && !changes(needs, raisedBy: raises.needs) {
                findings.append(Finding(.superfluousIgnore, at: site.place, subject: site.subject))
            }
        }
        for (site, raised) in exempted where !changes(ignoredNeeds, raisedBy: raised) {
            findings.append(Finding(.superfluousIgnore, at: site.place, subject: site.subject))
        }
        return findings.sorted()
    }

    /// Whether `raised` changes what the report lists of `needs`.
    private func changes(_ needs: Needs, raisedBy raised: Needs) -> Bool {
        func changes<Unshown>(_ needs: [PathPosition: Need<Unshown>], _ raised: [PathPosition: Need<Unshown>]) -> Bool {
            raised.contains { place, need in
                let unraised = needs[place]
                return unraised?.listing(given: compiledClauses)
                    != (unraised?.joined(with: need) ?? need).listing(given: compiledClauses)
            }
        }
        return changes(needs.parameters, raised.parameters) || changes(needs.imports, raised.imports)
    }

    /// The report of one build, less the findings in files `excluded` matches.
    ///
    /// - Throws: `UnmatchedTestModules` when the build has no module of a name it was given as a test module.
    public func report(excluding excluded: [Glob] = []) throws(UnmatchedTestModules) -> Report {
        try report(of: 1, excluding: excluded)
    }

    /// The report of `builds` builds, whose verdicts these are, less the findings in files `excluded` matches.
    ///
    /// - Throws: `UnmatchedTestModules` when no build given a name as a test module has a module so named.
    func report(of builds: Int, excluding excluded: [Glob]) throws(UnmatchedTestModules) -> Report {
        let unmatched = testModules.filter { !$0.value }.keys.sorted()
        guard unmatched.isEmpty else {
            let names = unmatched.joined(separator: ", ")
            throw UnmatchedTestModules(
                description: builds == 1
                    ? "the index store has no module named \(names)"
                    : "none of the \(builds) builds has a module named \(names)")
        }
        return Report(
            findings: findings().filter { finding in !excluded.contains { $0.matches(finding.path) } }, builds: builds)
    }
}

/// What `swiffery scan` and `swiffery combine` print: a section for each kind of finding.
public struct Report: Equatable, Sendable, CustomStringConvertible {
    /// What the report lists, sorted.
    public let findings: [Finding]
    /// How many builds' verdicts the report answers for.
    let builds: Int

    public var description: String {
        Finding.Kind.allCases.map { kind in
            "\(kind.title(of: builds)):\n" + findings.filter { $0.kind == kind }.map { "\($0)\n" }.joined()
        }.joined(separator: "\n")
    }
}

/// Names given as test modules that no build a report answers for has a module of.
public struct UnmatchedTestModules: Error, CustomStringConvertible {
    public let description: String
}

/// Verdicts that cannot be combined: they read the file at `path` with different contents, so their places in it
/// name different code.
public struct ContentMismatch: Error {
    public let path: String
}

/// Where in a first-party file something is written: its path relative to the root, its components joined by `/`,
/// and a position; for a declaration only the compiler writes, which one, as it can write several at one position.
struct PathPosition: Hashable, Comparable, Sendable, CustomStringConvertible {
    let path: String
    let position: Position
    /// The digest of the USR of the declaration only the compiler writes that it names.
    let compilerWritten: UInt64?

    var description: String {
        "\(path):\(position.line):\(position.column)" + (compilerWritten.map { " \($0)" } ?? "")
    }

    init(path: String, _ position: Position, compilerWritten: UInt64? = nil) {
        self.path = path
        self.position = position
        self.compilerWritten = compilerWritten
    }

    static func < (lhs: PathPosition, rhs: PathPosition) -> Bool {
        (lhs.path, lhs.position, lhs.compilerWritten ?? 0) < (rhs.path, rhs.position, rhs.compilerWritten ?? 0)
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

extension Set<PathPosition> {
    /// Whether a build compiled each clause starting at these places, as `compiled` holds every clause the builds
    /// compiled: until one has, the clause's code may change what the builds' verdicts show.
    func areCompiled(in compiled: Set<PathPosition>) -> Bool {
        isSubset(of: compiled)
    }
}

/// What a build's code shows of a declaration.
enum DeclarationVerdict: Joinable, Hashable, Sendable {
    /// Production code, which a build without `DEBUG` may compile outside the test modules, that compiled code such a
    /// build compiles uses.
    case used
    /// Tests or debug-only code that compiled code keeps alive.
    case usedTestOrDebugCode
    case listed(Listed)

    /// What the report can list of a declaration that is not used.
    struct Listed: Hashable, Sendable {
        let use: Use
        /// Where each clause no build compiled starts whose code may use it in what a build without `DEBUG` ships:
        /// none for tests or debug-only code.
        let mayUse: Set<PathPosition>
        /// Where each other clause no build compiled starts whose code may keep it alive, which matters while nothing
        /// compiled does.
        let mayUseInTestsOrDebugCode: Set<PathPosition>
        /// The declaration's kind and name, as `instance method 'reset()'`.
        let subject: String
        /// Where the types it is a member of, directly or not, are declared, in each build that lists it.
        let within: Set<PathPosition>

        init(
            use: Use, mayUse: Set<PathPosition>, mayUseInTestsOrDebugCode: Set<PathPosition>, subject: String,
            within: Set<PathPosition>
        ) {
            self.use = use
            switch use {
            case .unused:
                self.mayUse = mayUse
                self.mayUseInTestsOrDebugCode = mayUseInTestsOrDebugCode.subtracting(mayUse)
            case .usedOnlyByTestsOrDebugCode:
                self.mayUse = mayUse
                self.mayUseInTestsOrDebugCode = []
            case .unusedTestOrDebugCode:
                self.mayUse = []
                self.mayUseInTestsOrDebugCode = mayUse.union(mayUseInTestsOrDebugCode)
            case .usedTestOrDebugCode:
                (self.mayUse, self.mayUseInTestsOrDebugCode) = ([], [])
            }
            self.subject = subject
            self.within = within
        }

        func joined(with other: Listed) -> Listed {
            Listed(
                use: use.joined(with: other.use), mayUse: mayUse.union(other.mayUse),
                mayUseInTestsOrDebugCode: mayUseInTestsOrDebugCode.union(other.mayUseInTestsOrDebugCode),
                subject: min(subject, other.subject), within: within.intersection(other.within))
        }
    }

    /// Whether a build may ship a declaration that is not used, and whether compiled code keeps it alive.
    enum Use: CaseIterable, Sendable {
        /// Production code nothing compiled keeps alive.
        case unused
        /// Production code only tests or debug-only code keep alive.
        case usedOnlyByTestsOrDebugCode
        /// Tests or debug-only code in each build that judged it, which nothing compiled keeps alive.
        case unusedTestOrDebugCode
        /// Tests or debug-only code in each build that judged it, which one build's compiled code keeps alive: what a
        /// listed verdict and `DeclarationVerdict.usedTestOrDebugCode` give together.
        case usedTestOrDebugCode

        /// Whether a build may ship it: production code in one build is production code combined.
        var isProduction: Bool {
            self == .unused || self == .usedOnlyByTestsOrDebugCode
        }

        var isKeptAlive: Bool {
            self == .usedOnlyByTestsOrDebugCode || self == .usedTestOrDebugCode
        }

        private init(isProduction: Bool, isKeptAlive: Bool) {
            self =
                switch (isProduction, isKeptAlive) {
                case (true, false): .unused
                case (true, true): .usedOnlyByTestsOrDebugCode
                case (false, false): .unusedTestOrDebugCode
                case (false, true): .usedTestOrDebugCode
                }
        }

        func joined(with other: Use) -> Use {
            Use(isProduction: isProduction || other.isProduction, isKeptAlive: isKeptAlive || other.isKeptAlive)
        }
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
        switch (self, other) {
        case (.used, _), (_, .used):
            .used
        case (.usedTestOrDebugCode, .usedTestOrDebugCode):
            .usedTestOrDebugCode
        case (.usedTestOrDebugCode, .listed(let listed)), (.listed(let listed), .usedTestOrDebugCode):
            .listed(
                listed.use.joined(with: .usedTestOrDebugCode), mayUse: listed.mayUse,
                mayUseInTestsOrDebugCode: listed.mayUseInTestsOrDebugCode, subject: listed.subject,
                within: listed.within)
        case (.listed(let first), .listed(let second)):
            .listed(first.joined(with: second))
        }
    }

    /// How alive what a build without `DEBUG` ships keeps it: never, for tests and debug-only code.
    var shipping: Aliveness<PathPosition> {
        switch self {
        case .used: .alive
        case .usedTestOrDebugCode: .dead
        case .listed(let listed): listed.mayUse.isEmpty ? .dead : .undecided(by: listed.mayUse)
        }
    }

    /// How alive what anything compiled keeps it.
    var anywhere: Aliveness<PathPosition> {
        switch self {
        case .used, .usedTestOrDebugCode:
            return .alive
        case .listed(let listed):
            let clauses = listed.mayUse.union(listed.mayUseInTestsOrDebugCode)
            return listed.use.isKeptAlive ? .alive : clauses.isEmpty ? .dead : .undecided(by: clauses)
        }
    }

    /// The report's section for it when it is as alive as `shipping` and `anywhere` say, each at least what it says
    /// itself: none for what compiled code keeps alive, unless it is production code only tests or debug-only code
    /// keep alive; undecided while code no build compiled may raise it.
    func section(shipping: Aliveness<PathPosition>, anywhere: Aliveness<PathPosition>) -> Finding.Kind? {
        guard case .listed(let listed) = self else {
            return nil
        }
        guard listed.use.isProduction else {
            return anywhere == .alive ? nil : anywhere == .dead ? .unused : .undecided
        }
        switch (shipping, anywhere) {
        case (.alive, _): return nil
        case (.dead, .alive): return .usedOnlyByTestsOrDebugCode
        case (.dead, .dead): return .unused
        default: return .undecided
        }
    }
}

/// The rules by which a build keeps a declaration alive while it keeps others alive, over the places they are written,
/// that the build's own verdicts on another declaration at a keeper's place, or another build's verdicts, can make
/// bind: in each view, each whose kept declaration the build does not keep alive itself, for what compiling the
/// keepers' code needs, as that code stays while anything keeps their places and the build still compiles it.
///
/// A place a declaration the report can list is written at takes what the verdicts show of it; any other place, what
/// the rules keep whatever else is kept and until clauses are compiled: how alive the build shows it.
struct DeclarationRules: Joinable, Hashable, Sendable {
    /// The rules of what a build without `DEBUG` ships.
    var shipping: KeepRules
    /// The rules of everything compiled.
    var anywhere: KeepRules

    func joined(with other: DeclarationRules) -> DeclarationRules {
        DeclarationRules(
            shipping: shipping.joined(with: other.shipping), anywhere: anywhere.joined(with: other.anywhere))
    }
}

/// What directives raise of what builds show with none: how alive a place is in each view of what is compiled, and what
/// a parameter or an import needs.
struct Raises: Joinable, Hashable, Sendable {
    var shipping: [PathPosition: Aliveness<PathPosition>] = [:]
    var anywhere: [PathPosition: Aliveness<PathPosition>] = [:]
    var needs = Needs()

    func joined(with other: Raises) -> Raises {
        Raises(
            shipping: shipping.joined(with: other.shipping), anywhere: anywhere.joined(with: other.anywhere),
            needs: needs.joined(with: other.needs))
    }
}

/// What builds show, or directives raise, of what each named parameter of a function whose parameters a build judged,
/// at its name, and each import of a first-party file a build compiled, at its first token, needs.
struct Needs: Joinable, Hashable, Sendable {
    var parameters: [PathPosition: ParameterNeed] = [:]
    var imports: [PathPosition: ImportNeed] = [:]

    func joined(with other: Needs) -> Needs {
        Needs(parameters: parameters.joined(with: other.parameters), imports: imports.joined(with: other.imports))
    }
}

/// How alive the builds' verdicts and rules show the place of each declaration to be, and the report's section for
/// each the report can list, with no directive or as directives raise it.
struct DeclarationValues {
    private let verdicts: [PathPosition: DeclarationVerdict]
    private let shipping: KeepRules.FixedPoint
    private let anywhere: KeepRules.FixedPoint
    /// What the rules and the verdicts give each place with no directive; a dead place is left out.
    private let unraised:
        (shipping: [PathPosition: Aliveness<PathPosition>], anywhere: [PathPosition: Aliveness<PathPosition>])

    /// - Parameter compiled: Where each clause the builds compiled starts.
    init(
        _ verdicts: [PathPosition: DeclarationVerdict], rules: DeclarationRules, given compiled: Set<PathPosition>
    ) {
        self.verdicts = verdicts
        shipping = KeepRules.FixedPoint(rules.shipping, given: compiled)
        anywhere = KeepRules.FixedPoint(rules.anywhere, given: compiled)
        unraised = (
            shipping.values(besides: verdicts.lazy.map { ($0.key, $0.value.shipping) }),
            anywhere.values(besides: verdicts.lazy.map { ($0.key, $0.value.anywhere) })
        )
    }

    /// Whether what is compiled keeps a place alive when `raises` raise what the builds show with no directive.
    func isAliveAnywhere(raisedBy raises: Raises) -> (PathPosition) -> Bool {
        let raised = anywhere.raised(over: unraised.anywhere, by: raises.anywhere.lazy.map { ($0.key, $0.value) })
        return { (raised[$0] ?? unraised.anywhere[$0]) == .alive }
    }

    /// The section each listed place belongs in, before a listed type stands for its members, when `raises` raise
    /// what the builds show with no directive; a place that belongs in none is left out.
    func sections(raisedBy raises: Raises) -> [PathPosition: Finding.Kind] {
        let raised = self.raised(by: raises)
        var sections: [PathPosition: Finding.Kind] = [:]
        for place in verdicts.keys {
            sections[place] = section(of: place, raised)
        }
        return sections
    }

    /// Whether `raises` move a listed place out of the section `sections`, with no directive, put it in.
    func changes(_ sections: [PathPosition: Finding.Kind], raisedBy raises: Raises) -> Bool {
        let raised = self.raised(by: raises)
        return Set(raised.shipping.keys).union(raised.anywhere.keys).contains { place in
            verdicts[place] != nil && section(of: place, raised) != sections[place]
        }
    }

    /// The places `raises` and the rules raise, with what each is raised to, in each view.
    private func raised(
        by raises: Raises
    ) -> (shipping: [PathPosition: Aliveness<PathPosition>], anywhere: [PathPosition: Aliveness<PathPosition>]) {
        (
            shipping.raised(over: unraised.shipping, by: raises.shipping.lazy.map { ($0.key, $0.value) }),
            anywhere.raised(over: unraised.anywhere, by: raises.anywhere.lazy.map { ($0.key, $0.value) })
        )
    }

    private func section(
        of place: PathPosition,
        _ raised: (shipping: [PathPosition: Aliveness<PathPosition>], anywhere: [PathPosition: Aliveness<PathPosition>])
    ) -> Finding.Kind? {
        verdicts[place]!.section(
            shipping: raised.shipping[place] ?? unraised.shipping[place, default: .dead],
            anywhere: raised.anywhere[place] ?? unraised.anywhere[place, default: .dead])
    }
}

/// What a parameter needs, which is never unshown: nothing but its function's body can need it.
typealias ParameterNeed = Need<Never>
/// What an import needs.
typealias ImportNeed = Need<UnshownImport>

/// That code in an import's file may need it for what the build's store does not show.
struct UnshownImport: Hashable, Sendable {}

/// Whether a parameter or an import can go, by what a build compiled; `Unshown` is `Never` where it cannot be unshown.
enum Need<Unshown: Hashable & Sendable>: Joinable, Hashable, Sendable {
    /// Nothing the build compiled needs it: the report lists it, as its subject says, as `import of 'Library'`.
    case unneeded(String)
    /// Only code in clauses the build did not compile, which start at `by`, may need it: until a build compiles them,
    /// it is neither reported nor a veto. The build would list it as `subject` says but for that code; with no
    /// subject, it has no other verdict on it.
    case undecided(subject: String?, by: Set<PathPosition>)
    /// Nothing the build records needs it, and code in its file may need it for what the build's store does not show:
    /// it is a veto, and the report lists it as undecided, as its subject says.
    case unshown(String, Unshown)
    /// The code the build compiled shows that it cannot judge it.
    case notJudged
    case needed

    /// How the report lists a parameter or an import.
    enum Listing: Hashable {
        /// In the section of what can go.
        case unneeded(String)
        /// In the section of what the builds cannot show needed or not.
        case unshown(String, Unshown)
    }

    func joined(with other: Need) -> Need {
        func either(_ first: String?, _ second: String?) -> String? {
            [first, second].compactMap(\.self).min()
        }
        switch (self, other) {
        case (.needed, _), (_, .needed):
            return .needed
        case (.notJudged, _), (_, .notJudged):
            return .notJudged
        case (.unshown(let first, let unshown), let other), (let other, .unshown(let first, let unshown)):
            return .unshown(either(first, other.subject)!, unshown)
        case (.unneeded(let first), .unneeded(let second)):
            return .unneeded(min(first, second))
        case (.unneeded(let first), .undecided(let second, let clauses)),
            (.undecided(let second, let clauses), .unneeded(let first)):
            return .undecided(subject: either(first, second), by: clauses)
        case (.undecided(let first, let clauses), .undecided(let second, let others)):
            return .undecided(subject: either(first, second), by: clauses.union(others))
        }
    }

    /// What a finding calls it, where a build would list it.
    private var subject: String? {
        switch self {
        case .unneeded(let subject), .unshown(let subject, _): subject
        case .undecided(let subject, _): subject
        case .notJudged, .needed: nil
        }
    }

    /// How the report lists it when the builds compiled the clauses `compiled` holds, if it lists it.
    func listing(given compiled: Set<PathPosition>) -> Listing? {
        switch self {
        case .unneeded(let subject): .unneeded(subject)
        case .undecided(let subject, let clauses):
            clauses.areCompiled(in: compiled) ? subject.map(Listing.unneeded) : nil
        case .unshown(let subject, let unshown): .unshown(subject, unshown)
        case .notJudged, .needed: nil
        }
    }
}

/// The `public` and `open` keywords on first-party declarations that builds judged, and what keeps them.
struct PublicKeywords: Joinable, Hashable, Sendable {
    /// Each keyword a build judged, at the keyword.
    var judged: [PathPosition: PublicKeyword]
    /// What keeps them, besides the declaration a keyword is on being unused and an ignore directive covering it: the
    /// report lists a keyword the rules of no build keep.
    var rules: KeepRules
    /// The keywords each ignore directive covers, by the directive, which keeps them; none for a directive that covers
    /// no keyword the rules do not keep whatever else is kept.
    var ignored: [IgnoreSite: Set<PathPosition>]

    /// The same keywords and rules, less the verdict on each keyword the rules keep whatever else is kept, which no
    /// report lists, and less those keywords among what ignore directives cover.
    func simplified() -> PublicKeywords {
        let rules = rules.simplified()
        return PublicKeywords(
            judged: judged.filter { !rules.always.contains($0.key) }, rules: rules,
            ignored: ignored.mapValues { $0.filter { !rules.always.contains($0) } }.filter { !$0.value.isEmpty }
        )
    }

    func joined(with other: PublicKeywords) -> PublicKeywords {
        PublicKeywords(
            judged: judged.joined(with: other.judged), rules: rules.joined(with: other.rules),
            ignored: ignored.merging(other.ignored) { $0.union($1) })
    }

    /// The keywords kept when the declarations at `unused` are reported unused and the builds compiled the clauses
    /// `compiled` holds — one written on such a declaration is kept, as deleting the declaration deletes it — and the
    /// ignore directives that, were each the only one, would keep a keyword the report lists without any.
    func kept(
        whereUnused unused: Set<PathPosition>, given compiled: Set<PathPosition>
    ) -> (keywords: Set<PathPosition>, keepingIgnores: Set<IgnoreSite>) {
        let unignored = rules.kept(
            besides: judged.lazy.filter { !$0.value.declarations.isDisjoint(with: unused) }.map(\.key),
            given: compiled)
        let keepingIgnores = ignored.filter { _, covered in
            !covered.isSubset(of: unignored)
                && rules.kept(besides: unignored.union(covered), given: compiled).contains {
                    judged[$0] != nil && !unignored.contains($0)
                }
        }
        return (
            rules.kept(besides: unignored.union(ignored.values.joined()), given: compiled), Set(keepingIgnores.keys)
        )
    }
}

/// A `public` or `open` a build judged.
struct PublicKeyword: Joinable, Hashable, Sendable {
    /// The keyword, and the kind and name of the first declaration it is written on, as `public instance method
    /// 'reset()'`.
    let subject: String
    /// Where the declarations it is written on that the report can list are named.
    let declarations: Set<PathPosition>

    func joined(with other: PublicKeyword) -> PublicKeyword {
        PublicKeyword(subject: min(subject, other.subject), declarations: declarations.union(other.declarations))
    }
}

/// An ignore directive, or one name an `ignore:parameters` directive lists, as the finding that reports it.
struct IgnoreSite: Hashable, Comparable, Sendable, CustomStringConvertible {
    /// Where the directive's comment is.
    let place: PathPosition
    /// The directive as written, or `parameter 'name' in` and the directive.
    let subject: String

    var description: String {
        "\(place): \(subject)"
    }

    static func < (lhs: IgnoreSite, rhs: IgnoreSite) -> Bool {
        (lhs.place, lhs.subject) < (rhs.place, rhs.subject)
    }
}

/// What every build that reads a file finds in it, whatever it compiled: the malformed and unattached directives, the
/// unreadable resource files and the unresolved class names in resource files.
struct Note: Hashable, Comparable, Sendable {
    enum Kind: CaseIterable, Sendable {
        case unattachedDirective
        case malformedDirective
        case unreadableResource
        case unresolvedClassName

        var finding: Finding.Kind {
            switch self {
            case .unattachedDirective: .unattachedDirective
            case .malformedDirective: .malformedDirective
            case .unreadableResource: .unreadableResource
            case .unresolvedClassName: .unresolvedClassName
            }
        }
    }

    let kind: Kind
    /// The file's path relative to the root, its components joined by `/`.
    let path: String
    let place: Finding.Place
    let subject: String

    var finding: Finding {
        Finding(kind: kind.finding, path: path, place: place, subject: subject)
    }

    static func < (lhs: Note, rhs: Note) -> Bool {
        lhs.finding < rhs.finding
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
        /// A first-party Swift file no build compiled.
        case uncompiledFile
        /// A parameter its function's body does not use.
        case unusedParameter
        /// An import of a first-party module the file does not need.
        case unusedImport
        /// An import of a first-party module that nothing the builds record needs, and that code in its file may need
        /// for what a build's store does not show.
        case undecidedImport
        /// A `public` or `open` that no build needs: written `internal` in its place, or deleted from an extension, it
        /// leaves every module of every build compiling.
        case redundantPublic
        /// An ignore directive on compiled code, or a name of an `ignore:parameters` directive on a used function,
        /// that changes no other finding.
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

        /// The title of the report's section in a report of `builds` builds.
        func title(of builds: Int) -> String {
            switch self {
            case .unused: "Unused"
            case .usedOnlyByTestsOrDebugCode: "Used only by tests or debug-only code"
            case .undecided:
                builds == 1
                    ? "Undecided, as code this build did not compile may use them"
                    : "Undecided, as code none of the \(builds) builds compiled may use them"
            case .uncompiledFile:
                builds == 1
                    ? "Swift files this build did not compile" : "Swift files none of the \(builds) builds compiled"
            case .unusedParameter: "Unused parameters"
            case .unusedImport: "Unused imports"
            case .undecidedImport:
                builds == 1
                    ? "Undecided imports, as their files hold code whose needs the store does not show"
                    : "Undecided imports, as their files hold code whose needs the store of one of the \(builds) "
                        + "builds does not show"
            case .redundantPublic: "Redundant public and open"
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
        /// The whole file: one that cannot be read or that no build compiled, or a value in a format without lines.
        case file
        /// A line in a resource file, whose reader gives no column.
        case line(Int)
        /// A declaration's or a parameter's name, an import's first token, an access keyword, or a directive's comment.
        case position(line: Int, column: Int)
    }

    public let kind: Kind
    /// The file's path relative to the root, its components joined by `/`.
    public let path: String
    public let place: Place
    /// What is there: a declaration's kind and name, as `instance method 'reset()'`, an import's module, as
    /// `import of 'Foundation'`, an access keyword with the declaration it is written on, as `public struct 'Shelf'`, a
    /// directive or a class name as written, or why a resource file cannot be read.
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
