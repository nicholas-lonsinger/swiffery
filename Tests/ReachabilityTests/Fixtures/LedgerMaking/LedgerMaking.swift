import Ledger
import LedgerConformances
import LedgerIndexing
import LedgerOutliers
import LedgerProtocols

// What `LedgerReader` uses `Ledger`'s types through, and whose compilations load `LedgerConformances`,
// `LedgerIndexing` and `LedgerOutliers` through this module.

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

public protocol Refiled: Filed {}

// swiffery:ignore - uses the conformance its argument inherits from its superclass
@inlinable public func labelLeaf(_ leaf: Leaf) {
    useLabeled(leaf)
}

public struct Binder: Holding {
    public typealias Held = Stamp
}

public struct Entries: Sequence {
    public init() {}

    public func makeIterator() -> EntryIterator {
        EntryIterator()
    }
}

public struct EntryIterator: IteratorProtocol {
    public mutating func next() -> Entry? {
        nil
    }
}

public struct Reams: Sequence {
    public func makeIterator() -> IndexingIterator<[Ream]> {
        [].makeIterator()
    }
}

public struct OpaqueReams: Sequence {
    public func makeIterator() -> some IteratorProtocol<Ream> {
        [Ream]().makeIterator()
    }
}

public enum Shelfmark: Serial {
    case first = 1
}

public protocol Making {
    // swiffery:ignore - a conformance's witness infers it
    associatedtype Made

    // swiffery:ignore - a conformance witnesses it
    func make() -> Made
}
