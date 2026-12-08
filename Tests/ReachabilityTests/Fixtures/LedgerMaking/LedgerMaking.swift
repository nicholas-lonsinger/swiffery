import Ledger
import LedgerConformances
import LedgerIndexing
import LedgerProtocols

// What `LedgerReader` uses `Ledger`'s types through, and whose compilations load `LedgerConformances` and
// `LedgerIndexing` through this module.

public func makeEntry() -> Entry {
    Entry()
}

public func makeStamp() -> Stamp {
    Stamp()
}

public func makeShelf() -> Shelf<Entry> {
    Shelf()
}

public struct Rack<Item: Indexed> {}

public protocol Filed {
    // swiffery:ignore - a conformance takes it as its type witness, by default `Entry`, through `LedgerConformances`'s
    // conformance
    associatedtype Label: Labeled = Entry
}

public protocol Stored {
    // swiffery:ignore - a conformance's typealias witnesses it
    associatedtype Label: Labeled
}

public protocol Labeling {
    // swiffery:ignore - a conformance's witness infers it
    associatedtype Label: Labeled

    // swiffery:ignore - a conformance witnesses it
    func label() -> Label
}
