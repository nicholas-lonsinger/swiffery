// Members the compiler requires to be as accessible as their exported type, which another module names alone.

@dynamicMemberLookup
public struct Lookup {
    public init() {}

    public subscript(dynamicMember name: String) -> Int {
        name.count
    }
}

@resultBuilder
public enum Joined {
    public static func buildBlock(_ parts: String...) -> String {
        parts.joined()
    }
}

// The store records no call of a member the compiler calls for `@dynamicCallable`.
@dynamicCallable
public struct Caller {
    public init() {}

    public func dynamicallyCall(withArguments values: [Int]) -> Int {
        values.count
    }
}

// A protocol extension's member an exported type takes: the compiler requires it as accessible, or calls it where the
// store records no call.
public protocol LooksUp {}

extension LooksUp {
    public subscript(dynamicMember name: String) -> Int {
        name.count
    }
}

@dynamicMemberLookup
public struct InheritedLookup: LooksUp {
    public init() {}
}

public protocol CallsBack {}

extension CallsBack {
    public func dynamicallyCall(withArguments values: [Int]) -> Int {
        values.count
    }
}

@dynamicCallable
public struct InheritedCaller: CallsBack {
    public init() {}
}

@Joined
func joined() -> String {
    "a"
    "b"
}

func useCompilerCalled() {
    _ = Lookup().anything + joined().count
}
