import Ledger
import LedgerConformances
import LedgerProtocols

// The type of a public function's parameter uses the conformance its generic argument meets its requirement with.
// swiffery:ignore - uses a conformance in a public function's type
public func shelve(_ shelf: Shelf<Entry>) {}
