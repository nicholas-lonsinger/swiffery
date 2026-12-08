import LedgerConformances
import LedgerMaking
import LedgerProtocols

// swiffery:ignore - uses a conformance in a transparent body
@_transparent public func labelEntryTransparently() {
    useLabeled(makeEntry())
}
