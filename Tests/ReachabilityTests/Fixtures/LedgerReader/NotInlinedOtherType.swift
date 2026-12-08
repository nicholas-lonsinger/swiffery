import LedgerConformances // expect: unused-import import of 'LedgerConformances'

// Inlined code that gives a value of no type a conformance of the module is of.
// swiffery:ignore - uses no conformance in an inlined body
@inlinable public func twice() -> Int {
    1 + 1
}
