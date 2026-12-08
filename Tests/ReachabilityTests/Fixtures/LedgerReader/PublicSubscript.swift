import Ledger
import LedgerConformances
import LedgerProtocols

// swiffery:ignore - uses a conformance in a public subscript's type
public struct Shelves {
    public subscript(index: Int) -> Shelf<Entry> {
        Shelf()
    }
}
