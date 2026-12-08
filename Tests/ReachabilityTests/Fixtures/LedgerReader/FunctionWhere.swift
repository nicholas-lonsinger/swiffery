import Ledger
import LedgerConformances
import LedgerProtocols

// A public function's requirements, which its USR spells.
// swiffery:ignore - names a conformance in its requirement
public func shelveAll<Items: Sequence>(_ items: Items) where Items.Element == Shelf<Entry> {}
