import LedgerConformances
import LedgerProtocols

// The conformance of a literal's type, which the body names nothing of.
// swiffery:ignore - uses a conformance in an inlined body
@inlinable public func labelNumber() {
    useLabeled(1.5)
}
