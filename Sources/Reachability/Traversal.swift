/// What keeps a declaration alive: the declarations each of which keeps it alive on its own, and the pairs that keep it
/// alive together.
struct RetentionGraph {
    private(set) var keeps: [[SymbolID]]
    private(set) var keepsWithPartner: [[(partner: SymbolID, kept: SymbolID)]]

    init(symbolCount: Int) {
        keeps = Array(repeating: [], count: symbolCount)
        keepsWithPartner = Array(repeating: [], count: symbolCount)
    }

    mutating func keep(_ kept: SymbolID, aliveWith keeper: SymbolID) {
        keeps[keeper].append(kept)
    }

    mutating func keep(_ kept: SymbolID, aliveWithBoth first: SymbolID, and second: SymbolID) {
        keepsWithPartner[first].append((second, kept))
        keepsWithPartner[second].append((first, kept))
    }
}

/// The declarations a graph keeps alive from the roots reached so far.
struct Traversal {
    private let graph: RetentionGraph
    private(set) var isAlive: [Bool]

    init(graph: RetentionGraph) {
        self.graph = graph
        isAlive = Array(repeating: false, count: graph.keeps.count)
    }

    /// Adds roots, and everything they keep alive.
    mutating func reach(from roots: some Sequence<SymbolID>) {
        var pending: [SymbolID] = []
        func mark(_ symbol: SymbolID) {
            if !isAlive[symbol] {
                isAlive[symbol] = true
                pending.append(symbol)
            }
        }
        roots.forEach(mark)
        while let symbol = pending.popLast() {
            graph.keeps[symbol].forEach(mark)
            for (partner, kept) in graph.keepsWithPartner[symbol] where isAlive[partner] {
                mark(kept)
            }
        }
    }
}
