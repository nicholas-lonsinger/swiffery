import Ledger
import LedgerConformances
import LedgerProtocols

// A struct's stored property's wrapper is part of what the compiler checks of it.
// swiffery:ignore - uses a conformance in a property wrapper's argument
struct Sheet {
    @Marked<Entry> var count: Int = 0
}
