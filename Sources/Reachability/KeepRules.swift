/// What a build keeps of one judged kind and why, as rules over places: once every place of a set is kept, these
/// places are; and while a clause no build compiled may need them, these are. A kind whose verdict on one place
/// depends on verdicts on others carries every rule its build gives, fired or not, so that combined, the rules of each
/// build fire on what any build keeps.
///
/// Combining unions the rules, and what is kept is their least fixed point: the smallest set of places that holds every
/// rule of every build, so it holds each build's own.
struct KeepRules: Joinable, Hashable, Sendable {
    /// For each set of places, the places kept once every one of them is; those of the empty set are kept whatever else
    /// is.
    private(set) var rules: [Set<PathPosition>: Set<PathPosition>]
    /// For each set of clauses, by where they start, the places kept until every one of them is compiled: code in them
    /// may need the places, and a build that compiles it gives the rules that code needs.
    private(set) var untilCompiled: [Set<PathPosition>: Set<PathPosition>]

    init(
        rules: [Set<PathPosition>: Set<PathPosition>] = [:], untilCompiled: [Set<PathPosition>: Set<PathPosition>] = [:]
    ) {
        self.rules = rules
        self.untilCompiled = untilCompiled
    }

    /// Keeps `places` whatever else is kept.
    mutating func keep(_ places: some Sequence<PathPosition>) {
        rules[[], default: []].formUnion(places)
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
    /// `compiled` holds.
    func kept(besides: some Sequence<PathPosition>, given compiled: Set<PathPosition>) -> Set<PathPosition> {
        let rules = Array(rules)
        // For each rule, how many places of its set are not yet kept; for each place, the rules whose sets hold it.
        var missing = rules.map(\.key.count)
        var waiting: [PathPosition: [Int]] = [:]
        for (index, rule) in rules.enumerated() {
            for place in rule.key {
                waiting[place, default: []].append(index)
            }
        }
        var kept = Set<PathPosition>()
        var pending: [PathPosition] = []
        func keep(_ place: PathPosition) {
            if kept.insert(place).inserted {
                pending.append(place)
            }
        }
        for rule in rules where rule.key.isEmpty {
            rule.value.forEach(keep)
        }
        for (clauses, places) in untilCompiled where !clauses.areCompiled(in: compiled) {
            places.forEach(keep)
        }
        besides.forEach(keep)
        while let place = pending.popLast() {
            for index in waiting[place, default: []] {
                missing[index] -= 1
                if missing[index] == 0 {
                    rules[index].value.forEach(keep)
                }
            }
        }
        return kept
    }
}
