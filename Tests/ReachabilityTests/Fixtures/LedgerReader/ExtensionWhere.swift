import Ledger
import LedgerConformances
import LedgerProtocols

// The requirements of an extension with a public member.
// swiffery:ignore - names a conformance in its requirement
extension Crate where Item == Shelf<Entry> {
    public func count() -> Int {
        0
    }
}
