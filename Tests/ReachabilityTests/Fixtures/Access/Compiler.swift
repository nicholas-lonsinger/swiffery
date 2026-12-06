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

@Joined
func joined() -> String {
    "a"
    "b"
}

func useCompilerCalled() {
    _ = Lookup().anything + joined().count
}
