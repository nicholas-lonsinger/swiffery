import LedgerConformances // expect: unused-import import of 'LedgerConformances'

// swiffery:ignore - uses no conformance in a frozen type's initial value
@frozen public struct Tally {
    public var count: Int = 0
}
