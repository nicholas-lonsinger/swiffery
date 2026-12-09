import Ledger // expect: unused-import import of 'Ledger'
import LedgerMaking

// No type witness of `Entries`, or of one of its own, is a type an extension in `Ledger` declares a conformance of.
// swiffery:ignore - uses no conformance of an imported module in a public function's type
public func countEntries(_ entries: [Entries]) {}
