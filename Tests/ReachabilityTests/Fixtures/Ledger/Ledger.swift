import LedgerProtocols

// Types whose conformances other modules use without naming this module. `Stamp`'s, `Serial`'s and `Ream`'s
// conformances are declared in extensions, which a file using one where the compiler checks it must import this module
// for.

public struct Entry {
    public init() {}
}

public struct Stamp {
    public init() {}
}

extension Stamp: Labeled {}

public struct Café {}

open class Page {}

public final class Leaf: Page {}

public struct Folder: Holding {
    public typealias Held = Entry
}

public struct Serial: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {}
}

extension Serial: Hashable {}

public struct Ream {}

extension Ream: Sequence {
    public func makeIterator() -> EmptyCollection<Int>.Iterator {
        EmptyCollection<Int>().makeIterator()
    }
}
