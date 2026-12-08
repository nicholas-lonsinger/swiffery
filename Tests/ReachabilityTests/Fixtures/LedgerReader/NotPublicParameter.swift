import Ledger
import LedgerConformances // expect: unused-import import of 'LedgerConformances'
import LedgerProtocols

// swiffery:ignore - uses a conformance in an internal function's type
func shelveHere(_ shelf: Shelf<Entry>) {}
