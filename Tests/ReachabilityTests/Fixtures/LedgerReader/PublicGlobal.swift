import Ledger
import LedgerConformances
import LedgerIndexing // expect: unused-import import of 'LedgerIndexing'
import LedgerProtocols

// The variable's USR names the conformance, and the file's other imports are judged.
// swiffery:ignore - uses a conformance in a public global's type
public let entryShelf = Shelf<Entry>()
