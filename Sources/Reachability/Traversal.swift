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

    /// The declarations `roots` keep alive; with `onlyWhatShips`, in a build without `DEBUG`, where neither a
    /// declaration nor an edge such a build does not compile keeps anything alive.
    func alive(from roots: some Sequence<SymbolID>, onlyWhatShips: Bool) -> [Bool] {
        var isAlive = [Bool](repeating: false, count: keeps.count)
        keepAlive(from: roots, in: &isAlive, onlyWhatShips: onlyWhatShips)
        return isAlive
    }

    /// Marks in `isAlive`, which holds what the same traversal keeps alive from other roots, what `roots` keep alive
    /// besides, and returns what it marked.
    @discardableResult
    func keepAlive(from roots: some Sequence<SymbolID>, in isAlive: inout [Bool], onlyWhatShips: Bool) -> [SymbolID] {
        var marked: [SymbolID] = []
        func mark(_ symbol: SymbolID) {
            if !isAlive[symbol], !onlyWhatShips || ships[symbol] {
                isAlive[symbol] = true
                marked.append(symbol)
            }
        }
        roots.forEach(mark)
        var next = 0
        while next < marked.count {
            let symbol = marked[next]
            next += 1
            for edge in keeps[symbol] where !onlyWhatShips || edge.ships {
                mark(edge.kept)
            }
            for (partner, kept) in keepsWithPartner[symbol] where isAlive[partner] {
                mark(kept)
            }
        }
        return marked
    }
}
