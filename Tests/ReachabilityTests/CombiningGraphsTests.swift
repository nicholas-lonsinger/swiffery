import Foundation
import SourceFacts
import Testing

@testable import Reachability

/// Builds of one checkout, each taken from its retention graph to its verdict file by the scan's own
/// pipeline, then combined, against one traversal of every build's graph together: a build that compiles every clause,
/// in which a rule needed only to run its keepers binds only the build whose own code keeps them alive.
struct CombiningGraphsTests {
    @Test func combiningBuildsReportsWhatOneTraversalOfTheirGraphsShows() throws {
        for (checkout, builds) in Checkout.rarelyDrawn {
            try expectCombinedFindingsAreTheOracles(checkout, builds)
        }
        var generator = SeededGenerator(seed: 0x96a9)
        for _ in 0..<10000 {
            let checkout = generator.checkout()
            let builds = (0..<Int.random(in: 1...3, using: &generator)).map { _ in generator.build(of: checkout) }
            try expectCombinedFindingsAreTheOracles(checkout, builds)
        }
    }

    private func expectCombinedFindingsAreTheOracles(_ checkout: Checkout, _ builds: [Build]) throws {
        let files = try builds.map { build in
            try Verdicts(decoding: checkout.verdicts(of: build).encoded(), from: "build.json")
        }
        let combined = try files.dropFirst().reduce(files[0]) { try $0.combined(with: $1) }
        let oracle = Oracle(checkout: checkout, builds: builds)
        let isEveryClauseCompiled = checkout.clauses.indices.allSatisfy { clause in
            builds.contains { $0.compiled.contains(clause) }
        }
        if isEveryClauseCompiled {
            #expect(combined.findings() == oracle.findings, "\(checkout)\n\(builds)")
        } else {
            // Code no build compiled may keep alive what the oracle compiles it to keep, and the combination leaves
            // that undecided; what it reports unused or used only by tests, the oracle shows is.
            let sections = oracle.sections(ignoring: Set(checkout.ignores.indices))
            for finding in combined.findings() where [.unused, .usedOnlyByTestsOrDebugCode].contains(finding.kind) {
                let section = sections[finding.declaration] ?? nil
                #expect(section == .unused || section == finding.kind, "\(finding)\n\(checkout)\n\(builds)")
            }
        }
    }
}

/// A generated checkout: its declarations, the code that keeps one declaration alive while others are, its `#if`
/// clauses and its ignore directives, of which each build compiles a part.
private struct Checkout: CustomStringConvertible {
    struct Declaration {
        enum Kind {
            /// One the report can list.
            case listed
            /// One the report cannot list that is no part of another, as an extension.
            case unlisted
            /// A part of the declaration of this index, as an accessor of its property.
            case part(of: Int)
        }

        let kind: Kind
        /// The listed declaration it is a member of.
        let type: Int?
        /// The clause it is written in, by index; `nil` outside every clause.
        let clause: Int?
        /// Its module: a module's code uses only declarations of its own module and of lower ones.
        let module: Int

        var isListed: Bool {
            if case .listed = kind { true } else { false }
        }
    }

    /// Code that keeps `kept` alive while each of `keepers` is.
    struct Code {
        let keepers: [Int]
        let kept: Int
        let purpose: RetentionGraph.Purpose
        /// The clause it is written in; `nil` outside every clause.
        let clause: Int?
    }

    let declarations: [Declaration]
    let code: [Code]
    /// For each clause, whether its condition holds only with `DEBUG`.
    let clauses: [Bool]
    /// The declarations each ignore directive covers.
    let ignores: [[Int]]

    static let paths = ["A.swift", "B.swift"]

    var description: String {
        let declarations = declarations.enumerated().map { index, declaration in
            "d\(index): \(declaration.kind), type \(declaration.type.map(String.init) ?? "-"), clause "
                + "\(declaration.clause.map(String.init) ?? "-"), module \(declaration.module)"
        }
        let code = code.map { code in
            "\(code.keepers) -> \(code.kept) \(code.purpose) in clause \(code.clause.map(String.init) ?? "-")"
        }
        return (declarations + code + ["debug-only clauses \(clauses)", "ignores \(ignores)"]).joined(separator: "\n")
    }

    func place(of declaration: Int) -> FilePosition {
        FilePosition(file: declaration % 2, position: Position(line: declaration + 1, column: 1))
    }

    func pathPosition(of declaration: Int) -> PathPosition {
        PathPosition(path: Self.paths[declaration % 2], place(of: declaration).position)
    }

    func clausePlace(_ clause: ClauseID) -> PathPosition {
        PathPosition(path: Self.paths[0], Position(line: 50 + clause.index, column: 1))
    }

    func site(of ignore: Int) -> IgnoreSite {
        IgnoreSite(
            place: PathPosition(path: Self.paths[0], Position(line: 90 + ignore, column: 1)), subject: "i\(ignore)")
    }

    func ships(_ clause: Int?) -> Bool {
        clause.map { !clauses[$0] } ?? true
    }

    /// Whether `build` compiles what is written in `clause`.
    func compiles(_ build: Build, _ clause: Int?) -> Bool {
        clause.map(build.compiled.contains) ?? true
    }

    /// Whether `build` compiles `code` and every declaration it names.
    func compiles(_ build: Build, code: Code) -> Bool {
        compiles(build, code.clause)
            && (code.keepers + [code.kept]).allSatisfy { compiles(build, declarations[$0].clause) }
    }

    /// The verdicts the scan's pipeline gives `build`.
    func verdicts(of build: Build) -> Verdicts {
        let compiled = declarations.indices.filter { compiles(build, declarations[$0].clause) }
        let symbol = Dictionary(uniqueKeysWithValues: compiled.enumerated().map { ($1, $0) })
        var graph = RetentionGraph(ships: compiled.map { ships(declarations[$0].clause) })
        var namedWhereShipping: [SymbolID: Set<ClauseID>] = [:]
        var namedAnywhere: [SymbolID: Set<ClauseID>] = [:]
        for code in code {
            if compiles(build, code: code) {
                if code.keepers.count == 1 {
                    graph.keep(
                        symbol[code.kept]!, aliveWith: symbol[code.keepers[0]]!, ships: ships(code.clause),
                        for: code.purpose)
                } else {
                    graph.keep(
                        symbol[code.kept]!, aliveWithBoth: symbol[code.keepers[0]]!, and: symbol[code.keepers[1]]!,
                        for: code.purpose)
                }
            } else if let clause = code.clause, !build.compiled.contains(clause), let kept = symbol[code.kept] {
                namedAnywhere[kept, default: []].insert(ClauseID(file: 0, index: clause))
                if ships(clause) {
                    namedWhereShipping[kept, default: []].insert(ClauseID(file: 0, index: clause))
                }
            }
        }
        let placing = Placing(
            compiled.map { index in
                let declaration = declarations[index]
                let whole: SymbolID? =
                    if case .part(let whole) = declaration.kind { symbol[whole]! } else { nil }
                return Placing.Declaration(
                    definitions: [
                        Placing.Declaration.Definition(
                            place: place(of: index), isImplicit: false, ships: ships(declaration.clause))
                    ],
                    isListable: declaration.isListed, whole: whole, isInTestModules: build.isTest(declaration),
                    usr: "d\(index)")
            },
            paths: Self.paths)
        func root(_ declaration: Int) -> Traversals.Root {
            Traversals.Root(
                symbol: symbol[declaration]!,
                isProduction: !build.isTest(declarations[declaration]) && ships(declarations[declaration].clause))
        }
        let ignored = ignores.indices.compactMap { ignore -> (site: IgnoreSite, roots: [Traversals.Root])? in
            let covered = ignores[ignore].filter { symbol[$0] != nil }
            return covered.isEmpty ? nil : (site(of: ignore), covered.map(root))
        }
        let judged = placing.judge(
            Traversals(
                graph: graph, outside: [], namedWhereShipping: namedWhereShipping, namedAnywhere: namedAnywhere),
            roots: build.roots.filter { symbol[$0] != nil }.map(root), ignores: ignored,
            subject: { "declaration 'd\(compiled[$0])'" },
            enclosingType: { declarations[compiled[$0]].type.map { symbol[$0]! } },
            clausePlace: clausePlace)
        return Verdicts(
            digests: Dictionary(uniqueKeysWithValues: Self.paths.map { ($0, ContentDigest(value: 1)) }),
            compiledClauses: Set(build.compiled.map { clausePlace(ClauseID(file: 0, index: $0)) }),
            declarations: judged.verdicts, declarationRules: judged.rules, needs: Needs(),
            directives: judged.directives, ignored: judged.ignored, exempted: [:],
            publicKeywords: PublicKeywords(judged: [:], rules: KeepRules(), ignored: [:]), notes: [], testModules: [:],
            uncompiledSwiftFiles: [])
    }
}

extension Checkout {
    /// Checkouts with their builds that a run of the generator draws too rarely to meet.
    static let rarelyDrawn: [(Checkout, [Build])] = [
        // An unlisted declaration, as an extension, that code no build compiled names, keeping a declaration alive
        // with one only the other build keeps alive, in a clause only the first build compiles: no build's verdicts
        // show the declaration may be kept, and only the first build's file shows the extension undecided.
        (
            Checkout(
                declarations: [
                    Declaration(kind: .listed, type: nil, clause: nil, module: 0),
                    Declaration(kind: .unlisted, type: nil, clause: nil, module: 0),
                    Declaration(kind: .listed, type: nil, clause: 1, module: 0),
                ],
                code: [
                    Code(keepers: [0], kept: 1, purpose: .compiling, clause: 0),
                    Code(keepers: [1, 0], kept: 2, purpose: .compiling, clause: 1),
                ],
                clauses: [false, false], ignores: []),
            [
                Build(compiled: [1], testModules: 3, roots: []),
                Build(compiled: [], testModules: 3, roots: [0]),
            ]
        )
    ]
}

/// What one build of a checkout compiles and runs.
private struct Build: CustomStringConvertible {
    /// The clauses it compiles.
    let compiled: Set<Int>
    /// The lowest of its test modules: those from it up are tests, as what depends on tests is.
    let testModules: Int
    /// The declarations that run in it, if it compiles them.
    let roots: [Int]

    func isTest(_ declaration: Checkout.Declaration) -> Bool {
        declaration.module >= testModules
    }

    var description: String {
        "build compiling clauses \(compiled.sorted()), tests from module \(testModules), roots \(roots)"
    }
}

/// One traversal of every build's graph together, as if one build compiled all of the checkout: each build's own
/// traversal keeps alive what it keeps alive, and each build's code needed to compile its keepers keeps what it keeps
/// once its keepers are alive by any build's.
private struct Oracle {
    let checkout: Checkout
    let builds: [Build]

    /// The report the combined verdicts should give: each listed declaration in its section unless a type it is a
    /// member of is in the same one, and each ignore some build judged that changes no section when it is the only one.
    var findings: [Finding] {
        let reported = sections(ignoring: Set(checkout.ignores.indices))
        var findings: [Finding] = []
        for (declaration, kind) in reported {
            let typeSection = checkout.declarations[declaration].type.flatMap { reported[$0] ?? nil }
            if let kind, typeSection != kind {
                findings.append(
                    Finding(kind, at: checkout.pathPosition(of: declaration), subject: "declaration 'd\(declaration)'"))
            }
        }
        let unignored = sections(ignoring: [])
        for ignore in checkout.ignores.indices
        where builds.contains(where: { build in
            checkout.ignores[ignore].contains { checkout.compiles(build, checkout.declarations[$0].clause) }
        }) {
            if sections(ignoring: [ignore]) == unignored {
                let site = checkout.site(of: ignore)
                findings.append(Finding(.superfluousIgnore, at: site.place, subject: site.subject))
            }
        }
        return findings.sorted()
    }

    /// The section of each listed declaration some build compiles, with the ignores of `ignoring` and no other.
    func sections(ignoring ignores: Set<Int>) -> [Int: Finding.Kind?] {
        let shipping = alive(shipping: true, ignoring: ignores)
        let anywhere = alive(shipping: false, ignoring: ignores)
        var sections: [Int: Finding.Kind?] = [:]
        for (index, declaration) in checkout.declarations.enumerated() where declaration.isListed {
            let compiling = builds.filter { checkout.compiles($0, declaration.clause) }
            guard !compiling.isEmpty else {
                continue
            }
            let isProduction = checkout.ships(declaration.clause) && compiling.contains { !$0.isTest(declaration) }
            sections[index] =
                if isProduction {
                    shipping.contains(index) ? nil : anywhere.contains(index) ? .usedOnlyByTestsOrDebugCode : .unused
                } else {
                    anywhere.contains(index) ? nil : .unused
                }
        }
        return sections
    }

    /// What is alive in what ships, or in everything compiled.
    private func alive(shipping: Bool, ignoring ignores: Set<Int>) -> Set<Int> {
        var alive = Set<Int>()
        for build in builds {
            let roots = build.roots + ignores.flatMap { checkout.ignores[$0] }
            alive.formUnion(
                closure(
                    from: roots.filter { isRoot($0, of: build, shipping: shipping) },
                    applying: checkout.code.filter { checkout.compiles(build, code: $0) }, of: [build],
                    shipping: shipping))
        }
        return closure(
            from: alive, applying: checkout.code.filter { $0.purpose == .compiling },
            of: nil, shipping: shipping)
    }

    private func isRoot(_ declaration: Int, of build: Build, shipping: Bool) -> Bool {
        let written = checkout.declarations[declaration]
        return checkout.compiles(build, written.clause)
            && (!shipping || checkout.ships(written.clause) && !build.isTest(written))
    }

    /// What `start` keeps alive through `code`, as a build of `builds` compiles it: in what ships, only code a build
    /// ships, whose keepers it ships, keeps alive what it ships. With no builds given, code any build compiles, or that
    /// none does, binds as any build compiles it.
    private func closure(
        from start: some Sequence<Int>, applying code: [Checkout.Code], of builds: [Build]?, shipping: Bool
    ) -> Set<Int> {
        var alive = Set(start)
        var changed = true
        while changed {
            changed = false
            for code in code where !alive.contains(code.kept) && code.keepers.allSatisfy(alive.contains) {
                let compiling =
                    builds
                    ?? {
                        let compiling = self.builds.filter { checkout.compiles($0, code: code) }
                        return compiling.isEmpty ? self.builds : compiling
                    }()
                let binds =
                    !shipping
                    || compiling.contains { build in
                        checkout.ships(code.clause) && checkout.ships(checkout.declarations[code.kept].clause)
                            && code.keepers.allSatisfy { keeper in
                                let written = checkout.declarations[keeper]
                                return checkout.ships(written.clause) && (builds != nil || !build.isTest(written))
                            }
                    }
                if binds {
                    alive.insert(code.kept)
                    changed = true
                }
            }
        }
        return alive
    }
}

extension Finding {
    /// The generated declaration a finding of `CombiningGraphsTests` names.
    fileprivate var declaration: Int {
        guard case .position(let line, _) = place else {
            return -1
        }
        return line - 1
    }
}

extension SeededGenerator {
    /// A checkout of a few declarations in two files and three modules, a few clauses and a few ignore directives.
    fileprivate mutating func checkout() -> Checkout {
        func chance(_ percent: Int) -> Bool {
            Int.random(in: 0..<100, using: &self) < percent
        }
        let clauses = (0..<Int.random(in: 0...2, using: &self)).map { _ in chance(40) }
        func clause() -> Int? {
            clauses.isEmpty || chance(50) ? nil : Int.random(in: clauses.indices, using: &self)
        }
        var declarations: [Checkout.Declaration] = []
        var code: [Checkout.Code] = []
        for index in 0..<Int.random(in: 2...5, using: &self) {
            let listed = declarations.indices.filter { declarations[$0].isListed }
            if !listed.isEmpty, chance(20) {
                let whole = listed.randomElement(using: &self)!
                let written = declarations[whole]
                declarations.append(
                    Checkout.Declaration(
                        kind: .part(of: whole), type: nil, clause: written.clause, module: written.module))
                code.append(Checkout.Code(keepers: [whole], kept: index, purpose: .compiling, clause: written.clause))
                code.append(Checkout.Code(keepers: [index], kept: whole, purpose: .compiling, clause: written.clause))
                continue
            }
            let isListed = chance(75)
            if isListed, !listed.isEmpty, chance(25) {
                let type = listed.randomElement(using: &self)!
                let written = declarations[type]
                let clause = written.clause ?? clause()
                declarations.append(
                    Checkout.Declaration(kind: .listed, type: type, clause: clause, module: written.module))
                code.append(Checkout.Code(keepers: [index], kept: type, purpose: .compiling, clause: clause))
                continue
            }
            declarations.append(
                Checkout.Declaration(
                    kind: isListed ? .listed : .unlisted, type: nil, clause: clause(),
                    module: Int.random(in: 0...2, using: &self)))
        }
        for _ in 0..<Int.random(in: 0...10, using: &self) {
            let keepers = (0..<(chance(20) ? 2 : 1)).map { _ in Int.random(in: declarations.indices, using: &self) }
            let kept = Int.random(in: declarations.indices, using: &self)
            let written = (keepers + [kept]).compactMap { declarations[$0].clause }
            // A module uses only its own and lower ones', and code in a clause names only what that clause or no
            // clause declares. A pair's code is the declaration it keeps — an extension declaring a conformance, a
            // member overriding or witnessing — which names both keepers.
            let isPair = keepers.count == 2
            guard !keepers.contains(kept), Set(keepers).count == keepers.count,
                keepers.allSatisfy({ declarations[$0].module >= declarations[kept].module }), Set(written).count <= 1,
                !isPair || written.first == declarations[kept].clause
            else {
                continue
            }
            code.append(
                Checkout.Code(
                    keepers: keepers, kept: kept, purpose: chance(25) ? .running : .compiling,
                    clause: isPair ? written.first : written.first ?? clause()))
        }
        let ignores = (0..<Int.random(in: 0...2, using: &self)).map { _ in
            Array(
                Set(
                    (0..<Int.random(in: 1...2, using: &self)).map { _ in
                        Int.random(in: declarations.indices, using: &self)
                    }))
        }
        return Checkout(declarations: declarations, code: code, clauses: clauses, ignores: ignores)
    }

    /// A build of `checkout`: some of its clauses, its test modules, and what runs.
    fileprivate mutating func build(of checkout: Checkout) -> Build {
        Build(
            compiled: Set(checkout.clauses.indices.filter { _ in Bool.random(using: &self) }),
            testModules: Int.random(in: 1...3, using: &self),
            roots: checkout.declarations.indices.filter { _ in Int.random(in: 0..<4, using: &self) == 0 })
    }
}
