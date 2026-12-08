import Ledger
import LedgerConformances
import LedgerMaking

// A type witness of a conformance to a public protocol, whatever the conforming type's access.
// swiffery:ignore - witnesses an associated type
struct Storing: Stored {
    typealias Label = Entry
}
