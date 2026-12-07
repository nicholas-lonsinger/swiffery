import Foundation
import SourceFacts

/// Where a build's declarations are written, as its verdict file names them, and what its traversals show there.
///
/// A declaration is named by where it is written, and a part of one — an accessor, a deinitializer, a parameter, a
/// generic parameter — by the declaration it is a part of: a part's code is compiled while its declaration's is, and
/// the report deletes the two together. One only the compiler writes is named by its position and the digest of its
/// USR, as the compiler writes several at one position, such as the initializers a subclass inherits.
///
/// Several declarations can be written at one place, as a file's in two modules: a view shows the place as alive as
/// the most alive of them. A listed place shows the declarations the compiler writes at its position too, which the
/// report deletes with it.
struct Placing {
    /// A declaration as its place and its verdict need it.
    struct Declaration {
        struct Definition {
            let place: FilePosition
            /// Whether the compiler wrote it.
            let isImplicit: Bool
            /// Whether a build without `DEBUG` may compile it.
            let ships: Bool
        }

        /// Where the store defines it; none outside the analyzed code.
        let definitions: [Definition]
        /// Whether the report can list it where it is written: a user can delete it on its own.
        let isListable: Bool
        /// The declaration it is a part of.
        let whole: SymbolID?
        /// Whether every module that defines it is a test module.
        let isInTestModules: Bool
        /// What names it, with its position, when only the compiler writes it.
        let usr: String

        /// Whether a build without `DEBUG` may compile it: it is outside the analyzed code, or a definition ships.
        var ships: Bool {
            definitions.isEmpty || definitions.contains(where: \.ships)
        }
    }

    /// A place a verdict file names: where a declaration is written, and for one only the compiler writes, the digest
    /// of its USR.
    private struct Place: Hashable {
        let position: FilePosition
        let compilerWritten: UInt64?
    }

    /// What a build shows of its declarations, at their places, with no directive, and what its ignore directives
    /// raise of that, together and each alone.
    struct Judged {
        var verdicts: [PathPosition: DeclarationVerdict]
        var rules: DeclarationRules
        var directives: Raises
        var ignored: [IgnoreSite: Raises]
        /// What the build's traversals keep alive with no directive, and with every ignore directive.
        let withoutDirectives: Liveness
        let withDirectives: Liveness
    }

    private let declarations: [Declaration]
    /// The path of each file, relative to the root.
    private let paths: [String]
    /// The place each declaration is named by; `nil` outside the analyzed code.
    private let places: [Place?]
    /// Every declaration defined at each position a finding can name, those the compiler writes included.
    private let declared: [FilePosition: [SymbolID]]
    /// The declarations at each position a finding can name.
    private let listed: [FilePosition: [SymbolID]]
    /// Every other place a declaration is named by, with the declarations it names: an extension's, or a declaration's
    /// only the compiler writes.
    private let unlisted: [Place: [SymbolID]]
    /// Whether what is written at each place is production code: a build without `DEBUG` may compile it, and a
    /// declaration there is outside the test modules.
    private let isProduction: [Place: Bool]

    init(_ declarations: [Declaration], paths: [String]) {
        self.declarations = declarations
        self.paths = paths
        var declared: [FilePosition: [SymbolID]] = [:]
        var listed: [FilePosition: [SymbolID]] = [:]
        var ships: [FilePosition: Bool] = [:]
        for (id, declaration) in declarations.enumerated() {
            for definition in declaration.definitions {
                declared[definition.place, default: []].append(id)
                if declaration.isListable, !definition.isImplicit {
                    listed[definition.place, default: []].append(id)
                    ships[definition.place] = definition.ships
                }
            }
        }
        func place(_ id: SymbolID) -> Place? {
            let definitions = declarations[id].definitions
            guard let written = definitions.first(where: { !$0.isImplicit }) else {
                return definitions.first.map { definition in
                    Place(
                        position: definition.place,
                        compilerWritten: ContentDigest(of: Data(declarations[id].usr.utf8)).value)
                }
            }
            return Place(position: written.place, compilerWritten: nil)
        }
        places = declarations.indices.map { id in
            var named = id
            while let whole = declarations[named].whole, place(whole) != nil {
                named = whole
            }
            return place(named)
        }
        var isProduction: [Place: Bool] = [:]
        for (position, symbols) in listed {
            isProduction[Place(position: position, compilerWritten: nil)] =
                ships[position]! && !symbols.allSatisfy { declarations[$0].isInTestModules }
        }
        var unlisted: [Place: [SymbolID]] = [:]
        for (id, place) in places.enumerated() {
            if let place, place.compilerWritten != nil || listed[place.position] == nil {
                unlisted[place, default: []].append(id)
            }
        }
        for (place, here) in unlisted {
            isProduction[place] =
                here.contains { !declarations[$0].isInTestModules }
                && here.contains { id in
                    declarations[id].definitions.contains { $0.place == place.position && $0.ships }
                }
        }
        self.declared = declared
        self.listed = listed
        self.unlisted = unlisted
        self.isProduction = isProduction
    }

    /// What a build whose graph and roots `traversals` and `roots` give shows of its declarations, with no directive,
    /// and what each of `ignores`, by its site and the roots it adds, raises of that, together and each alone.
    ///
    /// - Parameter subject: What a finding calls a declaration.
    /// - Parameter enclosingType: The type a declaration is a member of, directly.
    /// - Parameter clausePlace: Where a clause starts.
    /// - Parameter alongside: Called with each ignore's index in `ignores` and what the build keeps alive with that
    ///   ignore alone.
    func judge(
        _ traversals: Traversals, roots: [Traversals.Root], ignores: [(site: IgnoreSite, roots: [Traversals.Root])],
        subject: (SymbolID) -> String, enclosingType: (SymbolID) -> SymbolID?,
        clausePlace: (ClauseID) -> PathPosition, alongside: (Int, Liveness) -> Void = { _, _ in }
    ) -> Judged {
        var without = traversals.liveness(from: roots)
        let with = traversals.liveness(from: roots + ignores.flatMap(\.roots))
        var verdicts: [PathPosition: DeclarationVerdict] = [:]
        verdicts.reserveCapacity(listed.count)
        for position in listed.keys {
            verdicts[pathPosition(Place(position: position, compilerWritten: nil))] = verdict(
                of: position, without, subject: subject, enclosingType: enclosingType, clausePlace: clausePlace)
        }
        let rules = rules(
            traversals.graph.rules(for: .compiling), without: without, with: with, clausePlace: clausePlace)
        let directives = raises(
            at: listed.keys.map { Place(position: $0, compilerWritten: nil) } + unlisted.keys,
            from: { values(of: $0, without) }, to: { values(of: $0, with) }, clausePlace: clausePlace)
        var ignored: [IgnoreSite: Raises] = [:]
        for (index, ignore) in ignores.enumerated() {
            let marks = traversals.keepAlive(from: ignore.roots, in: &without)
            let marked = Set((marks.shipping + marks.anywhere).compactMap { places[$0.symbol] })
            let raised = Dictionary(uniqueKeysWithValues: marked.map { ($0, values(of: $0, without)) })
            alongside(index, without)
            without.unmark(marks)
            ignored[ignore.site] = raises(
                at: marked, from: { values(of: $0, without) }, to: { raised[$0]! }, clausePlace: clausePlace)
        }
        return Judged(
            verdicts: verdicts, rules: rules, directives: directives, ignored: ignored, withoutDirectives: without,
            withDirectives: with)
    }

    /// How alive `view` shows the declarations a place names to be together: the most any of them is.
    private func standing(of place: Place, in view: AlivenessView) -> Aliveness<ClauseID> {
        let declarations = unlisted[place] ?? declared[place.position]!
        if declarations.contains(where: view.isKeptAlive) {
            return .alive
        }
        let clauses = declarations.compactMap { view[$0].clauses }
        return clauses.isEmpty ? .dead : .undecided(by: clauses.reduce(into: []) { $0.formUnion($1) })
    }

    /// What each view of `liveness` shows of a place: what ships keeps nothing alive that is not production code.
    private func values(
        of place: Place, _ liveness: Liveness
    ) -> (shipping: Aliveness<ClauseID>, anywhere: Aliveness<ClauseID>) {
        (
            isProduction[place] == false ? .dead : standing(of: place, in: liveness.shipping),
            standing(of: place, in: liveness.anywhere)
        )
    }

    /// What `liveness` shows of the declarations at a listed place.
    ///
    /// Production code is used when what ships keeps a declaration there alive; else used only by tests or debug-only
    /// code when something compiled keeps it alive, and unused otherwise, either undecided while code the store did
    /// not compile may raise it. Tests and debug-only code are used when something compiled keeps a declaration there
    /// alive, and else unused, undecided while code the store did not compile may keep it alive.
    private func verdict(
        of position: FilePosition, _ liveness: Liveness, subject: (SymbolID) -> String,
        enclosingType: (SymbolID) -> SymbolID?, clausePlace: (ClauseID) -> PathPosition
    ) -> DeclarationVerdict {
        let use: DeclarationVerdict.Use
        let mayUse: Set<ClauseID>
        let mayUseInTestsOrDebugCode: Set<ClauseID>
        let place = Place(position: position, compilerWritten: nil)
        let (shipping, anywhere) = values(of: place, liveness)
        if isProduction[place]! {
            if shipping == .alive {
                return .used
            }
            use = anywhere == .alive ? .usedOnlyByTestsOrDebugCode : .unused
            (mayUse, mayUseInTestsOrDebugCode) = (shipping.clauses ?? [], anywhere.clauses ?? [])
        } else {
            if anywhere == .alive {
                return .usedTestOrDebugCode
            }
            (use, mayUse, mayUseInTestsOrDebugCode) = (.unusedTestOrDebugCode, [], anywhere.clauses ?? [])
        }
        return .listed(
            use, mayUse: Set(mayUse.map(clausePlace)),
            mayUseInTestsOrDebugCode: Set(mayUseInTestsOrDebugCode.map(clausePlace)),
            subject: listed[position]!.map(subject).min()!, within: within(position, enclosingType))
    }

    /// The listed places of the types the declarations at a listed place are members of, directly or not.
    private func within(_ place: FilePosition, _ enclosingType: (SymbolID) -> SymbolID?) -> Set<PathPosition> {
        var types = Set<PathPosition>()
        for symbol in listed[place]! {
            var enclosing = enclosingType(symbol)
            while let type = enclosing {
                for definition in declarations[type].definitions where !definition.isImplicit {
                    if listed[definition.place] != nil {
                        types.insert(pathPosition(Place(position: definition.place, compilerWritten: nil)))
                    }
                }
                enclosing = enclosingType(type)
            }
        }
        return types
    }

    /// Each of `rules` whose kept declaration `without` does not keep alive, over the places of its declarations, in
    /// each view, with each place the report cannot list that `without` keeps alive, or keeps until clauses are
    /// compiled: whatever another build's verdicts keep alive, the code that makes the rule stays, and this build
    /// compiles it.
    ///
    /// A keeper alive is left out of a rule. A rule is carried only where each keeper's place holds what the keeper
    /// itself does, with and without the ignore directives: a declaration more alive at one place keeps nothing for
    /// another there. In what ships, a rule holds only where this build ships its keepers' code: a keeper in a test
    /// module, or debug-only, leaves it out, as another build that ships the same declaration gives the rules of the
    /// code it ships. A declaration only the compiler writes at a listed place keeps the place, which shows it.
    private func rules(
        _ rules: [RetentionGraph.Rule], without: Liveness, with: Liveness, clausePlace: (ClauseID) -> PathPosition
    ) -> DeclarationRules {
        var held: [Place: [(shipping: Aliveness<ClauseID>, anywhere: Aliveness<ClauseID>)]] = [:]
        func holds(_ place: Place) -> [(shipping: Aliveness<ClauseID>, anywhere: Aliveness<ClauseID>)] {
            if let values = held[place] {
                return values
            }
            let values = [values(of: place, without), values(of: place, with)]
            held[place] = values
            return values
        }

        var shipping: [Set<Place>: Set<Place>] = [:]
        var anywhere: [Set<Place>: Set<Place>] = [:]
        for rule in rules {
            guard let kept = places[rule.kept] else {
                continue
            }
            // The places of the keepers the view does not keep alive, if the rule is carried there.
            func keepers(
                _ views: [AlivenessView], _ value: (Place) -> [Aliveness<ClauseID>], onlyShipped: Bool
            ) -> Set<Place>? {
                guard !views[0].isKeptAlive(rule.kept), value(kept)[0] != .alive else {
                    return nil
                }
                var keepers = Set<Place>()
                for keeper in rule.keepers where !views[0].isKeptAlive(keeper) {
                    // Every declaration outside the analyzed code, the only kind with no place, is alive.
                    let place = places[keeper]!
                    guard value(place) == views.map({ $0[keeper] }),
                        !onlyShipped || declarations[keeper].ships && !declarations[keeper].isInTestModules
                    else {
                        return nil
                    }
                    keepers.insert(place)
                }
                return keepers.contains(kept) ? nil : keepers
            }
            if let keepers = keepers(
                [without.anywhere, with.anywhere], { holds($0).map(\.anywhere) }, onlyShipped: false)
            {
                anywhere[keepers, default: []].insert(kept)
            }
            if rule.ships, declarations[rule.kept].ships,
                let keepers = keepers(
                    [without.shipping, with.shipping], { holds($0).map(\.shipping) }, onlyShipped: true)
            {
                shipping[keepers, default: []].insert(kept)
            }
        }
        for place in unlisted.keys where place.compilerWritten != nil && listed[place.position] != nil {
            let listedPlace = Place(position: place.position, compilerWritten: nil)
            let (shippingValue, anywhereValue) = values(of: listedPlace, without)
            if anywhereValue != .alive {
                anywhere[[place], default: []].insert(listedPlace)
            }
            if shippingValue != .alive, isProduction[place]! {
                shipping[[place], default: []].insert(listedPlace)
            }
        }

        func keepRules(
            _ rules: [Set<Place>: Set<Place>], _ value: (Place) -> Aliveness<ClauseID>
        ) -> KeepRules {
            var carried = Dictionary(
                rules.map { (Set($0.key.map(pathPosition)), Set($0.value.map(pathPosition))) },
                uniquingKeysWith: { $0.union($1) })
            var untilCompiled: [Set<PathPosition>: Set<PathPosition>] = [:]
            for place in unlisted.keys {
                switch value(place) {
                case .dead:
                    break
                case .alive:
                    carried[[], default: []].insert(pathPosition(place))
                case .undecided(let clauses):
                    untilCompiled[Set(clauses.map(clausePlace)), default: []].insert(pathPosition(place))
                }
            }
            return KeepRules(rules: carried, untilCompiled: untilCompiled)
        }
        return DeclarationRules(
            shipping: keepRules(shipping) { values(of: $0, without).shipping },
            anywhere: keepRules(anywhere) { values(of: $0, without).anywhere })
    }

    /// What `after` shows of `places` above what `before` does, in each view.
    private func raises(
        at places: some Sequence<Place>,
        from before: (Place) -> (shipping: Aliveness<ClauseID>, anywhere: Aliveness<ClauseID>),
        to after: (Place) -> (shipping: Aliveness<ClauseID>, anywhere: Aliveness<ClauseID>),
        clausePlace: (ClauseID) -> PathPosition
    ) -> Raises {
        var raises = Raises()
        for place in places {
            let (previous, raised) = (before(place), after(place))
            if raised.shipping != previous.shipping {
                raises.shipping[pathPosition(place)] = raised.shipping.mapClauses(clausePlace)
            }
            if raised.anywhere != previous.anywhere {
                raises.anywhere[pathPosition(place)] = raised.anywhere.mapClauses(clausePlace)
            }
        }
        return raises
    }

    private func pathPosition(_ place: Place) -> PathPosition {
        PathPosition(
            path: paths[place.position.file], place.position.position, compilerWritten: place.compilerWritten)
    }
}

extension Aliveness {
    /// The same aliveness, each clause named by `transform` of it.
    func mapClauses<Other: Hashable>(_ transform: (Clause) -> Other) -> Aliveness<Other> {
        switch self {
        case .dead: .dead
        case .undecided(let clauses): .undecided(by: Set(clauses.map(transform)))
        case .alive: .alive
        }
    }
}
