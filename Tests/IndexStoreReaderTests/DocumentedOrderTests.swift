import Testing

@testable import IndexStoreReader

/// A record's symbols, occurrences and relations come out in their documented order, equal symbols merged, however
/// the library hands them out.
struct DocumentedOrderTests {
    /// Every symbol once, in the documented order: by USR, name, kind, subkind, language, then properties.
    static let symbols = [
        IndexSymbol(usr: "c:@F@area", name: "area", kind: .function, subkind: .none, properties: [], language: .c),
        IndexSymbol(usr: "s:1A", name: "A", kind: .struct, subkind: .none, properties: [], language: .swift),
        IndexSymbol(usr: "s:1A", name: "A", kind: .class, subkind: .none, properties: [], language: .swift),
        IndexSymbol(usr: "s:1A", name: "a", kind: .struct, subkind: .none, properties: [], language: .swift),
        IndexSymbol(
            usr: "s:1B", name: "get", kind: .instanceMethod, subkind: .accessorGetter, properties: [],
            language: .swift),
        IndexSymbol(
            usr: "s:1B", name: "get", kind: .instanceMethod, subkind: .accessorSetter, properties: [],
            language: .swift),
        IndexSymbol(usr: "s:1C", name: "C", kind: .function, subkind: .none, properties: [], language: .c),
        IndexSymbol(usr: "s:1C", name: "C", kind: .function, subkind: .none, properties: [], language: .swift),
        IndexSymbol(
            usr: "s:1C", name: "C", kind: .function, subkind: .none, properties: .swiftAsync, language: .swift),
    ]

    /// Every occurrence, symbols named by their index in `symbols`, in the documented order: by line, column,
    /// symbol, roles, then relations, each occurrence's relations by symbol, then roles.
    static let occurrences = [
        Occurrence(1, 5, 1, .definition),
        Occurrence(1, 9, 0, .reference, [(1, .containedBy)]),
        Occurrence(2, 3, 0, [.reference, .call], [(4, .calledBy), (4, .containedBy)]),
        Occurrence(2, 3, 2, .reference),
        Occurrence(2, 3, 2, [.reference, .read]),
        Occurrence(2, 3, 2, [.reference, .read], [(1, .containedBy)]),
        Occurrence(2, 3, 2, [.reference, .read], [(3, .containedBy)]),
        Occurrence(2, 3, 2, [.reference, .read], [(3, .containedBy), (8, .calledBy)]),
        Occurrence(2, 20, 5, .reference),
        Occurrence(10, 1, 8, .definition, [(5, .childOf), (7, .overrideOf)]),
        Occurrence(10, 12, 6, .reference, [(8, .containedBy)]),
    ]

    /// Copies of some symbols, which the library hands out when one symbol is declared more than once.
    static let repeated = [1, 1, 5, 8]

    @Test func everyOrderTheLibraryCouldUseGivesTheDocumentedOne() {
        var generator = SplitMix64(seed: 0x5EED)
        for _ in 0..<500 {
            let record = Self.scrambled(using: &generator).inDocumentedOrder()
            #expect(record.symbols == Self.symbols)
            #expect(record.occurrences == Self.occurrences.map(\.value))
        }
    }

    /// The record in an arbitrary order, each occurrence and relation naming an arbitrary copy of its symbol.
    static func scrambled(using generator: inout SplitMix64) -> IndexRecord {
        let symbols = (Self.symbols + repeated.map { Self.symbols[$0] }).shuffled(using: &generator)
        func copy(of symbol: Int) -> Int {
            symbols.indices.filter { symbols[$0] == Self.symbols[symbol] }.randomElement(using: &generator)!
        }
        let occurrences = Self.occurrences.map { occurrence in
            SymbolOccurrence(
                symbol: copy(of: occurrence.value.symbol),
                roles: occurrence.value.roles,
                line: occurrence.value.line,
                column: occurrence.value.column,
                relations: occurrence.value.relations.map {
                    SymbolRelation(symbol: copy(of: $0.symbol), roles: $0.roles)
                }.shuffled(using: &generator))
        }.shuffled(using: &generator)
        return IndexRecord(name: "scrambled", symbols: symbols, occurrences: occurrences)
    }

    struct Occurrence {
        let value: SymbolOccurrence

        init(
            _ line: Int, _ column: Int, _ symbol: Int, _ roles: SymbolRoles, _ relations: [(Int, SymbolRoles)] = []
        ) {
            value = SymbolOccurrence(
                symbol: symbol, roles: roles, line: line, column: column,
                relations: relations.map { SymbolRelation(symbol: $0.0, roles: $0.1) })
        }
    }
}

/// The SplitMix64 generator, so that every run shuffles alike.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
