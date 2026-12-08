import LedgerConformances
import LedgerMaking
import LedgerProtocols

// `firstItem(of:)` gives `Entries.Element`, `Entry`, which no declaration the store records a reference to names.
// swiffery:ignore - uses a conformance of a type witness in an inlined body
@inlinable public func labelFirstEntry() {
    if let entry = firstItem(of: Entries()) {
        useLabeled(entry)
    }
}
