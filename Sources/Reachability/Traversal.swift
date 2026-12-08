/// What keeps a declaration alive: the declarations each of which keeps it alive on its own, and the pairs that keep it
/// alive together.
struct RetentionGraph {
    /// What a rule says the kept declaration is needed for while its keepers are alive.
    enum Purpose {
        /// Compiling the keepers' code, or the keepers themselves: a build that compiles that code needs the kept
        /// declaration whichever build keeps the keepers alive, as the code stays while one does.
        case compiling
        /// Only running the keepers: deleting the kept declaration leaves every build compiling, and a build needs it
        /// only while its own code keeps the keepers alive.
        case running
    }

    /// A rule as verdicts on the places of its keepers can make it bind: once each of `keepers` is alive, `kept` is.
    struct Rule {
        let keepers: [SymbolID]
        let kept: SymbolID
        /// Whether a build without `DEBUG` may compile the code that makes the rule.
        let ships: Bool
    }

    private struct Edge {
        let kept: SymbolID
        /// Whether a build without `DEBUG` may compile the code that makes the edge.
        let ships: Bool
        let purpose: Purpose
    }

    private struct Pair {
        let first: SymbolID
        let second: SymbolID
        let kept: SymbolID
        let purpose: Purpose
    }

    /// For each declaration, whether a build without `DEBUG` may compile it.
    private let ships: [Bool]
    private var keeps: [[Edge]]
    private var pairs: [Pair] = []
    /// For each declaration, the pairs in `pairs` it is one of, by index.
    private var pairsWith: [[Int]]

    init(ships: [Bool]) {
        self.ships = ships
        keeps = Array(repeating: [], count: ships.count)
        pairsWith = Array(repeating: [], count: ships.count)
    }

    /// How many declarations it holds.
    var count: Int {
        ships.count
    }

    mutating func keep(_ kept: SymbolID, aliveWith keeper: SymbolID, ships: Bool = true, for purpose: Purpose) {
        keeps[keeper].append(Edge(kept: kept, ships: ships, purpose: purpose))
    }

    mutating func keep(_ kept: SymbolID, aliveWithBoth first: SymbolID, and second: SymbolID, for purpose: Purpose) {
        pairsWith[first].append(pairs.count)
        if second != first {
            pairsWith[second].append(pairs.count)
        }
        pairs.append(Pair(first: first, second: second, kept: kept, purpose: purpose))
    }

    /// Every rule that keeps a declaration alive for `purpose`, each once.
    func rules(for purpose: Purpose) -> [Rule] {
        var rules: [Rule] = []
        for (keeper, edges) in keeps.enumerated() {
            for edge in edges where edge.purpose == purpose {
                rules.append(Rule(keepers: [keeper], kept: edge.kept, ships: edge.ships))
            }
        }
        for pair in pairs where pair.purpose == purpose {
            rules.append(Rule(keepers: [pair.first, pair.second], kept: pair.kept, ships: true))
        }
        return rules
    }

    /// Raises each of `seeds` in `view` to the aliveness it comes with, and each declaration a raised one keeps alive
    /// to what its keepers give it; with `onlyWhatShips`, in a build without `DEBUG`, where neither a declaration nor
    /// an edge such a build does not compile keeps anything alive. Returns each declaration it raised with what it was
    /// before, in the order it raised them.
    @discardableResult
    func raise(
        _ seeds: some Sequence<(SymbolID, Aliveness<ClauseID>)>, in view: inout AlivenessView, onlyWhatShips: Bool
    ) -> [(symbol: SymbolID, previous: Aliveness<ClauseID>)] {
        var raised: [(symbol: SymbolID, previous: Aliveness<ClauseID>)] = []
        var pending: [SymbolID] = []
        func raise(_ symbol: SymbolID, to aliveness: Aliveness<ClauseID>) {
            guard !onlyWhatShips || ships[symbol], let previous = view.raise(symbol, to: aliveness) else {
                return
            }
            raised.append((symbol, previous))
            pending.append(symbol)
        }
        for (symbol, aliveness) in seeds {
            raise(symbol, to: aliveness)
        }
        while let symbol = pending.popLast() {
            let aliveness = view[symbol]
            for edge in keeps[symbol] where !onlyWhatShips || edge.ships {
                raise(edge.kept, to: aliveness)
            }
            for index in pairsWith[symbol] {
                let pair = pairs[index]
                let partner = pair.first == symbol ? pair.second : pair.first
                raise(pair.kept, to: aliveness.together(with: view[partner]))
            }
        }
        return raised
    }
}

/// How alive one traversal shows each declaration to be: whether compiled code keeps it alive, and for the few that
/// only code this store did not compile may keep alive, the clauses of that code.
struct AlivenessView {
    private var isAlive: [Bool]
    private var undecided: [SymbolID: Set<ClauseID>] = [:]

    /// Every declaration dead.
    init(count: Int) {
        isAlive = [Bool](repeating: false, count: count)
    }

    subscript(symbol: SymbolID) -> Aliveness<ClauseID> {
        if isAlive[symbol] {
            return .alive
        }
        return undecided[symbol].map(Aliveness.undecided) ?? .dead
    }

    /// Whether compiled code keeps the declaration alive.
    func isKeptAlive(_ symbol: SymbolID) -> Bool {
        isAlive[symbol]
    }

    /// Raises the declaration to what it and `aliveness` give together, and returns what it was if that raised it.
    mutating func raise(_ symbol: SymbolID, to aliveness: Aliveness<ClauseID>) -> Aliveness<ClauseID>? {
        guard !isAlive[symbol] else {
            return nil
        }
        switch aliveness {
        case .dead:
            return nil
        case .alive:
            isAlive[symbol] = true
            guard !undecided.isEmpty else {
                return .dead
            }
            return undecided.removeValue(forKey: symbol).map(Aliveness.undecided) ?? .dead
        case .undecided(let clauses):
            let previous = undecided[symbol]
            let joined = previous?.union(clauses) ?? clauses
            guard joined != previous else {
                return nil
            }
            undecided[symbol] = joined
            return previous.map(Aliveness.undecided) ?? .dead
        }
    }

    /// Sets the declaration back to what `raise` returned.
    mutating func restore(_ symbol: SymbolID, to aliveness: Aliveness<ClauseID>) {
        isAlive[symbol] = aliveness == .alive
        undecided[symbol] = aliveness.clauses
    }
}

/// How alive something is shown to be, in increasing order, each clause named by a `Clause`.
enum Aliveness<Clause: Hashable>: Hashable {
    /// Nothing keeps it alive.
    case dead
    /// Code no build compiled may keep it alive: the code of these clauses, or what that code keeps alive.
    case undecided(by: Set<Clause>)
    /// Compiled code keeps it alive.
    case alive

    /// What two keepers that keep something alive only together give it.
    func together(with partner: Aliveness) -> Aliveness {
        switch (self, partner) {
        case (.dead, _), (_, .dead): .dead
        case (.alive, .alive): .alive
        case (.alive, .undecided(let clauses)), (.undecided(let clauses), .alive): .undecided(by: clauses)
        case (.undecided(let first), .undecided(let second)): .undecided(by: first.union(second))
        }
    }

    /// The most either shows.
    func joined(with other: Aliveness) -> Aliveness {
        switch (self, other) {
        case (.alive, _), (_, .alive): .alive
        case (.dead, let other), (let other, .dead): other
        case (.undecided(let first), .undecided(let second)): .undecided(by: first.union(second))
        }
    }

    /// The clauses whose code may keep it alive, when only such code may.
    var clauses: Set<Clause>? {
        if case .undecided(let clauses) = self { clauses } else { nil }
    }
}

extension Aliveness<PathPosition> {
    /// What it shows once the builds compiled the clauses `compiled` holds: a build that compiled a clause gives the
    /// rules its code makes, so only a clause no build compiled leaves it undecided.
    func settled(given compiled: Set<PathPosition>) -> Aliveness {
        guard case .undecided(let clauses) = self else {
            return self
        }
        let open = clauses.filter { !compiled.contains($0) }
        return open.isEmpty ? .dead : .undecided(by: open)
    }
}

extension Aliveness: Joinable {}

extension Aliveness: Sendable where Clause: Sendable {}
