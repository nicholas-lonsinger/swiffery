import LedgerConformances
import LedgerMaking
import LedgerProtocols

// swiffery:ignore - uses a conformance in a body emitted into its callers
@_alwaysEmitIntoClient public func labelEntryEverywhere() {
    useLabeled(makeEntry())
}
