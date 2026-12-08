import Ledger
import LedgerConformances
import LedgerProtocols

// A struct declared in a body checks its stored properties as any other.
// swiffery:ignore - uses a conformance in a local struct's property's type
func shelveLocally() -> Int {
    struct Local {
        let shelf: Shelf<Entry>
    }
    return MemoryLayout<Local>.size
}
