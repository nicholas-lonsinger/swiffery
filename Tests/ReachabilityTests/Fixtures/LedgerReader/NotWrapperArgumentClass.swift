import Ledger
import LedgerConformances // expect: unused-import import of 'LedgerConformances'
import LedgerProtocols

// swiffery:ignore - uses a conformance in a class's property wrapper's argument
final class Ledgerbook {
    @Marked<Entry> var count: Int = 0
}
