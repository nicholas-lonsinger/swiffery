/// What keeps a declaration alive: the declarations each of which keeps it alive on its own, and the pairs that keep it
/// alive together.
struct RetentionGraph {
    private struct Edge {
        let kept: SymbolID
        /// Whether a build without `DEBUG` compiles the code that makes the edge.
        let ships: Bool
    }

    /// For each declaration, whether a build without `DEBUG` compiles it.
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

    /// The declarations `roots` keep alive; with `onlyWhatShips`, in a build without `DEBUG`, where neither a
    /// declaration nor an edge such a build does not compile keeps anything alive.
    func alive(from roots: some Sequence<SymbolID>, onlyWhatShips: Bool) -> [Bool] {
        var isAlive = [Bool](repeating: false, count: keeps.count)
        var pending: [SymbolID] = []
        func mark(_ symbol: SymbolID) {
            if !isAlive[symbol], !onlyWhatShips || ships[symbol] {
                isAlive[symbol] = true
                pending.append(symbol)
            }
        }
        roots.forEach(mark)
        while let symbol = pending.popLast() {
            for edge in keeps[symbol] where !onlyWhatShips || edge.ships {
                mark(edge.kept)
            }
            for (partner, kept) in keepsWithPartner[symbol] where isAlive[partner] {
                mark(kept)
            }
        }
        return isAlive
    }
}
