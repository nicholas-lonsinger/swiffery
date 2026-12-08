import Ledger
import LedgerConformances
import LedgerProtocols

// The requirements of a conditional conformance.
// swiffery:ignore - names a conformance in its requirement
extension Crate: @retroactive Labeled where Item == Shelf<Entry> {}
