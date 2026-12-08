import Ledger
import LedgerConformances
import LedgerIndexing
import LedgerProtocols

// `[Entry]` uses `Array`'s conformance, which the store records no reference to `Array` at.
// swiffery:ignore - uses a conformance in a public typealias
public typealias EntriesShelf = Shelf<[Entry]>
