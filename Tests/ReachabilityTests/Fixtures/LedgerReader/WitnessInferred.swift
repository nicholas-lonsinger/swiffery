import Ledger
import LedgerConformances
import LedgerMaking

// The same, inferred from the witness of a requirement.
// swiffery:ignore - infers a type witness
struct Labeler: Labeling {
    func label() -> Entry {
        Entry()
    }
}
