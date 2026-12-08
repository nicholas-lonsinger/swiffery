import Ledger
import LedgerConformances
import LedgerProtocols

// The code's `self` is of the type its declaration's extension extends.
// swiffery:ignore - extends a type with a method using a conformance of `self`
extension Entry {
    // swiffery:ignore - uses a conformance of `self` in an inlined body
    @inlinable public func labelSelf() {
        useLabeled(self)
    }
}
