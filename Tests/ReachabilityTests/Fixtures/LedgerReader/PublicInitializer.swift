import Ledger
import LedgerConformances
import LedgerProtocols

// swiffery:ignore - uses a conformance in a public initializer's type
public struct Shelving {
    public init(_ shelf: Shelf<Entry>) {}
}
