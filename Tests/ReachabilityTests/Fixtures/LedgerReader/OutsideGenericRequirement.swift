import Ledger
import LedgerMaking

// `FlattenSequence` requires its base's `Element`, `Ream`, to be a `Sequence`, which an extension in `Ream`'s own module
// declares: nothing written names it, and the function's USR spells no conformance its type's module declares.
// swiffery:ignore - uses a conformance of a type witness in a public function's type
public func flattenReams(_ reams: FlattenSequence<Reams>) {}
