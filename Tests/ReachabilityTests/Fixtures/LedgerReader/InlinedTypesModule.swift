import Ledger
import LedgerMaking
import LedgerProtocols

// A conformance an extension in the type's own module declares needs that module, which the body names nothing of.
// swiffery:ignore - uses a conformance in an inlined body
@inlinable public func labelStamp() {
    useLabeled(makeStamp())
}
