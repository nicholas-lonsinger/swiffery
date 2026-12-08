import Ledger
import LedgerConformances
import LedgerProtocols

// A generic type's requirements, whatever its access.
// swiffery:ignore - names a conformance in its requirement
struct Gathered<Item> where Item == Shelf<Entry> {}
