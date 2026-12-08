import Ledger
import LedgerConformances
import LedgerIndexing // expect: unused-import import of 'LedgerIndexing'
import LedgerProtocols

// A struct's stored property's type, whatever its access.
// swiffery:ignore - uses a conformance in a struct's property's type
struct Shelver {
    let shelf: Shelf<Entry>
}
