import Ledger
import LedgerConformances
import LedgerProtocols

// The store records no type of a typealias but the references in what it names.
// swiffery:ignore - uses a conformance in a public typealias
public typealias EntryShelf = Shelf<Entry>
