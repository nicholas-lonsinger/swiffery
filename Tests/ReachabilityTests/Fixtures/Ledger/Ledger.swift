import LedgerProtocols

// Types whose conformances other modules use without naming this module. `Stamp`'s conformance is declared in an
// extension, which a file using it in inlined code must import this module for.

public struct Entry {
    public init() {}
}

public struct Stamp {
    public init() {}
}

extension Stamp: Labeled {}
