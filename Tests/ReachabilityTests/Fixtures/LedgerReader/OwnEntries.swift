import Ledger

// `OwnWitnessName` names this conformance's type witness in this module, where the store records it.
// swiffery:ignore - its conformance's type witness is named in another file
public struct OwnEntries: Sequence {
    public func makeIterator() -> IndexingIterator<[Entry]> {
        [].makeIterator()
    }
}
