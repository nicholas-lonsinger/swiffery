import LedgerConformances
import LedgerMaking
import LedgerProtocols

// The store records nothing at `Element`, a type witness the compiler infers in another module.
// swiffery:ignore - uses a conformance of a type witness named in an inlined body
@inlinable public func labelElement() {
    useLabeledType(Entries.Element.self)
}
