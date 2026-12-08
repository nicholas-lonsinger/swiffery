import LedgerConformances // expect: unused-import import of 'LedgerConformances'
import LedgerMaking

// `LedgerConformances` declares a conformance of `Entry`, which this inlined code gives no value of.
// swiffery:ignore - uses no conformance of an imported module in an inlined body
@inlinable public func stampOnly() {
    _ = makeStamp()
}
