import Ledger
import LedgerMaking

// `OpaqueReams.Element` is `Ream` by its witness's opaque result type, which its USR does not spell.
// swiffery:ignore - uses a conformance of a type witness in a public function's type
public func flattenOpaqueReams(_ reams: FlattenSequence<OpaqueReams>) {}
