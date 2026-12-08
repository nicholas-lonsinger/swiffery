import Ledger
import LedgerConformances // expect: unused-import import of 'LedgerConformances'
import LedgerProtocols

// swiffery:ignore - uses a conformance in a class's property's type
final class ShelfKeeper {
    let shelf = Shelf<Entry>()
}
