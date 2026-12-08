import LedgerConformances // expect: unused-import import of 'LedgerConformances'
import LedgerMaking
import LedgerProtocols

// An opaque result type's underlying type uses no conformance the compiler checks.
// swiffery:ignore - returns an opaque type
public func someLabeled() -> some Labeled {
    makeEntry()
}
