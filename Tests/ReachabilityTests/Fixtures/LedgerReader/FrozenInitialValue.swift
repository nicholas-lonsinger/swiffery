import LedgerConformances
import LedgerMaking
import LedgerProtocols

// The initial value of a `@frozen` type's property is inlined code.
// swiffery:ignore - uses a conformance in a frozen type's initial value
@frozen public struct Label {
    public var item: any Labeled = makeEntry()
}
