import LedgerConformances // expect: unused-import import of 'LedgerConformances'

// swiffery:ignore - uses no conformance in a default argument
public func tally(_ count: Int = 0) -> Int {
    count
}
