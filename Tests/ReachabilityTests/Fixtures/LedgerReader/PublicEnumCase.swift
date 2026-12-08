import Ledger
import LedgerConformances
import LedgerProtocols

// swiffery:ignore - uses a conformance in a public enum case's associated value
public enum Shelved {
    case shelf(Shelf<Entry>)
}
