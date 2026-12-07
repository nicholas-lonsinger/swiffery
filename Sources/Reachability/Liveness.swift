/// What a build's traversals keep alive, in each view a verdict is about.
struct Liveness {
    /// In a build without `DEBUG`: what the compiled code that ships uses, from the roots that are not tests, and what
    /// code the store did not compile may use that such a build may compile outside the test modules.
    var shipping: AlivenessView
    /// In the store's build: what compiled code keeps alive from every root, and what code the store did not compile
    /// may keep alive.
    var anywhere: AlivenessView

    /// What one traversal raised in each view, with what it was before.
    struct Marks {
        let shipping: [(symbol: SymbolID, previous: Aliveness<ClauseID>)]
        let anywhere: [(symbol: SymbolID, previous: Aliveness<ClauseID>)]
    }

    mutating func unmark(_ marks: Marks) {
        marks.shipping.reversed().forEach { shipping.restore($0.symbol, to: $0.previous) }
        marks.anywhere.reversed().forEach { anywhere.restore($0.symbol, to: $0.previous) }
    }
}

/// A build's retention graph, and what every traversal of it starts from besides its roots.
struct Traversals {
    /// A declaration alive whatever else is: what runs, or is used from outside what the store compiled.
    struct Root {
        let symbol: SymbolID
        /// Whether it keeps what it roots alive in a build without `DEBUG`: it is outside the test modules, and such a
        /// build may compile the code that makes it a root.
        let isProduction: Bool
    }

    let graph: RetentionGraph
    /// The declarations outside the analyzed code, alive whatever uses them.
    private let outside: [SymbolID]
    /// What the names in the clauses the store did not compile may refer to, each with the clauses that name it: those
    /// a build without `DEBUG` may compile outside the test modules, and all of them.
    private let namedWhereShipping: [SymbolID: Set<ClauseID>]
    private let namedAnywhere: [SymbolID: Set<ClauseID>]

    init(
        graph: RetentionGraph, outside: [SymbolID], namedWhereShipping: [SymbolID: Set<ClauseID>],
        namedAnywhere: [SymbolID: Set<ClauseID>]
    ) {
        self.graph = graph
        self.outside = outside
        self.namedWhereShipping = namedWhereShipping
        self.namedAnywhere = namedAnywhere
    }

    func liveness(from roots: [Root]) -> Liveness {
        var liveness = Liveness(
            shipping: AlivenessView(count: graph.count), anywhere: AlivenessView(count: graph.count))
        let production = outside + roots.filter(\.isProduction).map(\.symbol)
        let all = outside + roots.map(\.symbol)
        graph.raise(production.lazy.map { ($0, .alive) }, in: &liveness.shipping, onlyWhatShips: true)
        graph.raise(
            namedWhereShipping.lazy.map { ($0, .undecided(by: $1)) }, in: &liveness.shipping, onlyWhatShips: true)
        graph.raise(all.lazy.map { ($0, .alive) }, in: &liveness.anywhere, onlyWhatShips: false)
        graph.raise(namedAnywhere.lazy.map { ($0, .undecided(by: $1)) }, in: &liveness.anywhere, onlyWhatShips: false)
        return liveness
    }

    /// Raises in `liveness` what `roots` keep alive besides, and returns what it raised in each view.
    func keepAlive(from roots: [Root], in liveness: inout Liveness) -> Liveness.Marks {
        let production = roots.filter(\.isProduction).map { ($0.symbol, Aliveness<ClauseID>.alive) }
        let all = roots.map { ($0.symbol, Aliveness<ClauseID>.alive) }
        return Liveness.Marks(
            shipping: graph.raise(production, in: &liveness.shipping, onlyWhatShips: true),
            anywhere: graph.raise(all, in: &liveness.anywhere, onlyWhatShips: false))
    }
}
