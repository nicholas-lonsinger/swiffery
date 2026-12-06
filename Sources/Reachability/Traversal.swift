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
        _ seeds: some Sequence<(SymbolID, Aliveness)>, in view: inout [Aliveness], onlyWhatShips: Bool
    ) -> [(symbol: SymbolID, previous: Aliveness)] {
        var raised: [(symbol: SymbolID, previous: Aliveness)] = []
        var pending: [SymbolID] = []
        func raise(_ symbol: SymbolID, to aliveness: Aliveness) {
            guard !onlyWhatShips || ships[symbol] else {
                return
            }
            let joined = view[symbol].joined(with: aliveness)
            if joined != view[symbol] {
                raised.append((symbol, view[symbol]))
                view[symbol] = joined
                pending.append(symbol)
            }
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

/// How alive a traversal shows a declaration to be, in increasing order.
enum Aliveness: Equatable {
    /// Nothing keeps it alive.
    case dead
    /// Code this store did not compile may keep it alive: the code of these clauses, or what that code keeps alive.
    case undecided(by: Set<ClauseID>)
    /// Code this store compiled keeps it alive.
    case alive

    /// What two keepers each of which keeps a declaration alive on its own give it.
    func joined(with other: Aliveness) -> Aliveness {
        switch (self, other) {
        case (.alive, _), (_, .alive): .alive
        case (.dead, let aliveness), (let aliveness, .dead): aliveness
        case (.undecided(let first), .undecided(let second)): .undecided(by: first.union(second))
        }
    }

    /// What two keepers that keep a declaration alive only together give it.
    func together(with partner: Aliveness) -> Aliveness {
        switch (self, partner) {
        case (.dead, _), (_, .dead): .dead
        case (.alive, .alive): .alive
        default: .undecided(by: clauses.union(partner.clauses))
        }
    }

    /// The clauses whose code may keep it alive; none when compiled code keeps it alive, or nothing does.
    var clauses: Set<ClauseID> {
        if case .undecided(let clauses) = self { clauses } else { [] }
    }
}
