import LedgerConformances // expect: unused-import import of 'LedgerConformances'
import LedgerMaking
import LedgerProtocols

// Code the compiler does not inline finds a conformance through any module its compilation loads.
// swiffery:ignore - uses a conformance in a public function's body
public func labelEntryHere() {
    useLabeled(makeEntry())
}
