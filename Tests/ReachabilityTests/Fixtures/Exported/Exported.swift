// Compiled by two builds, the left with `ExportedLeft` and the right with `ExportedRight`, as each platform's target
// holds files of its own; each line's `combined` markers are what the two scans' verdicts show together.

public protocol Probing {
    func probe() -> Int
}

public func probed(_ probing: some Probing) -> Int {
    #if LEFT
    let named = settled() + settledAndIgnored()
    #else
    let named = settled() + settledAndIgnored() + 1
    #endif
    return probing.probe() + LeftConformer().probe() + RightConformer().probe() + IgnoredConformer().probe() + offset()
        + platformOffset() + named
}

// Only its own module calls it.
public func offset() -> Int { // expect: redundant-public public function 'offset()'
    0
}

// Each build calls it in its own module, and names it in a clause only the other build compiles.
public func settled() -> Int { // expect combined: redundant-public public function 'settled()'
    0
}

// As `settled()`: each scan keeps it for the other build's clause, so only combined does the ignore keep it.
// swiffery:ignore - kept public // expect left: superfluous-ignore // expect right: superfluous-ignore
public func settledAndIgnored() -> Int {
    0
}

// Only the right build's code calls it, in its own module.
public func calleeOnTheRight() -> Int { // expect left: unused function 'calleeOnTheRight()' // expect right: redundant-public public function 'calleeOnTheRight()' // expect combined: redundant-public public function 'calleeOnTheRight()'
    0
}

// The left build's conformance makes `probe()` a witness there, and only the right build's tool names the type.
public struct LeftConformer { // expect left: redundant-public public struct 'LeftConformer'
    public func probe() -> Int { // expect left: redundant-public public instance method 'probe()' // expect right: redundant-public public instance method 'probe()'
        1
    }
}

// The right build's conformance makes `probe()` a witness there, and only the left build's tool names the type.
public struct RightConformer { // expect right: redundant-public public struct 'RightConformer'
    public func probe() -> Int { // expect left: redundant-public public instance method 'probe()' // expect right: redundant-public public instance method 'probe()'
        2
    }
}

// As `RightConformer`: each scan would report `probe()` but for the ignore, and combined, the right build's conformance
// keeps it.
public struct IgnoredConformer { // expect right: redundant-public public struct 'IgnoredConformer'
    // swiffery:ignore - kept public // expect combined: superfluous-ignore
    public func probe() -> Int {
        3
    }
}

public protocol Linking {
    associatedtype Next

    func link() -> Next
}

public func linked<Link: Linking>(_ linking: Link) -> Link.Next {
    _ = Head().link().link()
    return linking.link()
}

// The left build's tool names `Head`; the right build's conformance keeps its `link()`, whose result keeps `Middle`;
// the left build's conformance keeps `Middle`'s `link()`, whose result keeps `Tail`.
public struct Head { // expect right: redundant-public public struct 'Head'
    public func link() -> Middle { // expect left: redundant-public public instance method 'link()' // expect right: redundant-public public instance method 'link()'
        Middle()
    }
}

public struct Middle { // expect left: redundant-public public struct 'Middle' // expect right: redundant-public public struct 'Middle'
    public func link() -> Tail { // expect left: redundant-public public instance method 'link()' // expect right: redundant-public public instance method 'link()'
        Tail()
    }
}

public struct Tail {} // expect left: redundant-public public struct 'Tail' // expect right: redundant-public public struct 'Tail'
