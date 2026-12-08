import Ledger
import LedgerIndexing
import LedgerMaking
import LedgerProtocols

// `Tray<Binder>`'s conformance, which `LedgerIndexing` declares, needs that of `Binder.Held`, `Stamp`, which an
// extension in `Ledger` declares: the function's USR names `Stamp` only in the conformances it spells.
// swiffery:ignore - uses a conformance in a public function's type
public func shelveTray(_ shelf: Shelf<Tray<Binder>>) {}
