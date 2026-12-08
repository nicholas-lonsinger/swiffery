import Ledger
import LedgerConformances
import LedgerProtocols

// A protocol's requirements, whatever its access.
// swiffery:ignore - names a conformance in its requirement
protocol ShelfHolding where Self.Item == Shelf<Entry> {
    // swiffery:ignore - the protocol's requirement names it
    associatedtype Item
}
