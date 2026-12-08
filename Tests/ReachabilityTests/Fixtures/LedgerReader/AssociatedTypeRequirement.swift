import Ledger
import LedgerConformances
import LedgerProtocols

// `Pocket` requires its argument's `Held` to conform, so `Pocket<Folder>` uses `Entry`'s conformance, which nothing
// written names.
// swiffery:ignore - uses a conformance in a public typealias
public typealias FolderPocket = Pocket<Folder>
