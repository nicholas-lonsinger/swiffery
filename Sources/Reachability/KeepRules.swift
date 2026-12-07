/// What a build keeps of one judged kind and why, as rules over places: once every place of a set is kept, these
/// places are; and while a clause no build compiled may need them, these are. A kind whose verdict on one place
/// depends on verdicts on others carries every rule its build gives, fired or not, so that combined, the rules of each
/// build fire on what any build keeps.
///
/// What a place is kept as is an `Aliveness`: kept, kept until each of some clauses is compiled, or not kept. A rule
/// keeps its places as the least of what its set's places are kept as, waiting on every clause any of them waits on.
/// Combining unions the rules, and what is kept is their least fixed point: the least that holds every rule of every
/// build, so it holds each build's own.
struct KeepRules: Joinable, Hashable, Sendable {
    /// For each set of places, the places kept once every one of them is; those of the empty set are kept whatever else
    /// is.
    let rules: [Set<PathPosition>: Set<PathPosition>]
    /// For each set of clauses, by where they start, the places kept until every one of them is compiled: code in them
    /// may need the places, and a build that compiles it gives the rules that code needs.
    let untilCompiled: [Set<PathPosition>: Set<PathPosition>]

    init(
        rules: [Set<PathPosition>: Set<PathPosition>] = [:], untilCompiled: [Set<PathPosition>: Set<PathPosition>] = [:]
    ) {
        self.rules = rules
        self.untilCompiled = untilCompiled
    }

    /// The same rules, stated as the places they keep whatever else is kept, and each other rule over the places
    /// outside those: a set that holds the places holds one of these rules exactly when it holds the rule it comes
    /// from, so with any other build's rules these keep what those do.
    func simplified() -> KeepRules {
        let always = KeepRules(rules: rules).kept(besides: [], given: [])
        var simplified: [Set<PathPosition>: Set<PathPosition>] = always.isEmpty ? [:] : [[]: always]
        // `subtracting(always)` walks the whole of `always`, however few places it is called on.
        func outside(_ places: Set<PathPosition>) -> Set<PathPosition> {
            places.filter { !always.contains($0) }
        }
        for (once, kept) in rules where !kept.isSubset(of: always) {
            simplified[outside(once), default: []].formUnion(outside(kept))
        }
        return KeepRules(
            rules: simplified, untilCompiled: untilCompiled.mapValues(outside).filter { !$0.value.isEmpty })
    }

    /// The places kept whatever else is.
    var always: Set<PathPosition> {
        rules[[], default: []]
    }

    func joined(with other: KeepRules) -> KeepRules {
        KeepRules(
            rules: rules.merging(other.rules) { $0.union($1) },
            untilCompiled: untilCompiled.merging(other.untilCompiled) { $0.union($1) })
    }

    /// The least set of places that holds every rule and contains `besides`, when the builds compiled the clauses
    /// `compiled` holds: each place kept, or kept until a clause no build compiled is.
    func kept(besides: some Sequence<PathPosition>, given compiled: Set<PathPosition>) -> Set<PathPosition> {
        Set(values(besides: besides.lazy.map { ($0, .alive) }, given: compiled).keys)
    }

    /// What each place is kept as, by the least values that hold every rule and are at least `besides`, when the
    /// builds compiled the clauses `compiled` holds; a place kept as nothing is left out.
    func values(
        besides: some Sequence<(PathPosition, Aliveness<PathPosition>)>, given compiled: Set<PathPosition>
    ) -> [PathPosition: Aliveness<PathPosition>] {
        FixedPoint(self, given: compiled).values(besides: besides)
    }

    /// The rules indexed by the places they wait on, to raise values to their least fixed point from any start.
    struct FixedPoint {
        private let rules: [(once: Set<PathPosition>, keep: Set<PathPosition>)]
        /// For each place, the rules in `rules` whose sets hold it, by index.
        private let waiting: [PathPosition: [Int]]
        /// What the rules keep whatever else is kept, and until clauses are compiled.
        private let seeds: [(PathPosition, Aliveness<PathPosition>)]
        private let compiled: Set<PathPosition>

        init(_ keepRules: KeepRules, given compiled: Set<PathPosition>) {
            rules = keepRules.rules.filter { !$0.key.isEmpty }.map { ($0.key, $0.value) }
            var waiting: [PathPosition: [Int]] = [:]
            for (index, rule) in rules.enumerated() {
                for place in rule.once {
                    waiting[place, default: []].append(index)
                }
            }
            self.waiting = waiting
            seeds =
                keepRules.always.map { ($0, .alive) }
                + keepRules.untilCompiled.flatMap { clauses, places in places.map { ($0, .undecided(by: clauses)) } }
            self.compiled = compiled
        }

        /// The least values that hold every rule and are at least `besides`; a place kept as nothing is left out.
        func values(
            besides: some Sequence<(PathPosition, Aliveness<PathPosition>)>
        ) -> [PathPosition: Aliveness<PathPosition>] {
            raised(over: [:], by: seeds + besides)
        }

        /// The places that raising `values`, the least that held every rule, to at least `seeds` and to the least
        /// that holds every rule raises, with what each is raised to.
        func raised(
            over values: [PathPosition: Aliveness<PathPosition>],
            by seeds: some Sequence<(PathPosition, Aliveness<PathPosition>)>
        ) -> [PathPosition: Aliveness<PathPosition>] {
            var raised: [PathPosition: Aliveness<PathPosition>] = [:]
            var pending: [PathPosition] = []
            func current(_ place: PathPosition) -> Aliveness<PathPosition> {
                raised[place] ?? values[place, default: .dead]
            }
            func raise(_ place: PathPosition, to value: Aliveness<PathPosition>) {
                let value = value.settled(given: compiled)
                guard value != .dead else {
                    return
                }
                let previous = current(place)
                let joined = previous.joined(with: value)
                if joined != previous {
                    raised[place] = joined
                    pending.append(place)
                }
            }
            for (place, value) in seeds {
                raise(place, to: value)
            }
            while let place = pending.popLast() {
                for index in waiting[place, default: []] {
                    let value = rules[index].once.reduce(Aliveness.alive) { $0.together(with: current($1)) }
                    if value != .dead {
                        rules[index].keep.forEach { raise($0, to: value) }
                    }
                }
            }
            return raised
        }
    }
}
