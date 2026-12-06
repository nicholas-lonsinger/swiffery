/// What keeps a declaration alive: the declarations each of which keeps it alive on its own, and the pairs that keep it
/// alive together.
struct RetentionGraph {
    private struct Edge {
        let kept: SymbolID
        /// Whether a build without `DEBUG` may compile the code that makes the edge.
        let ships: Bool
    }

    /// For each declaration, whether a build without `DEBUG` may compile it.
    private let ships: [Bool]
    private var keeps: [[Edge]]
    private var keepsWithPartner: [[(partner: SymbolID, kept: SymbolID)]]

    init(ships: [Bool]) {
        self.ships = ships
        keeps = Array(repeating: [], count: ships.count)
        keepsWithPartner = Array(repeating: [], count: ships.count)
    }

    mutating func keep(_ kept: SymbolID, aliveWith keeper: SymbolID, ships: Bool = true) {
        keeps[keeper].append(Edge(kept: kept, ships: ships))
    }

    mutating func keep(_ kept: SymbolID, aliveWithBoth first: SymbolID, and second: SymbolID) {
        keepsWithPartner[first].append((second, kept))
        keepsWithPartner[second].append((first, kept))
    }

    /// Raises each of `seeds` in `view` to the aliveness it comes with, and each declaration a raised one keeps alive
    /// to what its keepers give it; with `onlyWhatShips`, in a build without `DEBUG`, where neither a declaration nor
    /// an edge such a build does not compile keeps anything alive. Returns each declaration it raised with what it was
    /// before, in the order it raised them.
    @discardableResult
    func raise(
        _ seeds: some Sequence<(SymbolID, Aliveness)>, in view: inout AlivenessView, onlyWhatShips: Bool
    ) -> [(symbol: SymbolID, previous: Aliveness)] {
        var raised: [(symbol: SymbolID, previous: Aliveness)] = []
        var pending: [SymbolID] = []
        func raise(_ symbol: SymbolID, to aliveness: Aliveness) {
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
            for (partner, kept) in keepsWithPartner[symbol] {
                raise(kept, to: aliveness.together(with: view[partner]))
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

    subscript(symbol: SymbolID) -> Aliveness {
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
    mutating func raise(_ symbol: SymbolID, to aliveness: Aliveness) -> Aliveness? {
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
    mutating func restore(_ symbol: SymbolID, to aliveness: Aliveness) {
        isAlive[symbol] = aliveness == .alive
        undecided[symbol] = aliveness.clauses
    }
}

/// How alive a traversal shows a declaration to be, in increasing order.
enum Aliveness: Equatable {
    /// Nothing keeps it alive.
    case dead
    /// Code this store did not compile may keep it alive: the code of these clauses, or what that code keeps alive.
    case undecided(by: Set<ClauseID>)
    /// Code this store compiled keeps it alive.
    case alive

    /// What two keepers that keep a declaration alive only together give it.
    func together(with partner: Aliveness) -> Aliveness {
        switch (self, partner) {
        case (.dead, _), (_, .dead): .dead
        case (.alive, .alive): .alive
        case (.alive, .undecided(let clauses)), (.undecided(let clauses), .alive): .undecided(by: clauses)
        case (.undecided(let first), .undecided(let second)): .undecided(by: first.union(second))
        }
    }

    /// The clauses whose code may keep it alive, when only such code may.
    var clauses: Set<ClauseID>? {
        if case .undecided(let clauses) = self { clauses } else { nil }
    }
}
