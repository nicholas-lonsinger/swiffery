import Ledger
import LedgerConformances
import LedgerIndexing // expect: unused-import import of 'LedgerIndexing'
import LedgerMaking
import LedgerProtocols

// The same, the type inferred from a call.
// swiffery:ignore - uses a conformance in a struct's property's inferred type
struct InferredShelver {
    let shelf = makeShelf()
}
