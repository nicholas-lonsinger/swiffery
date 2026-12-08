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

// The members of a protocol extension and of an open class that another module's types, which no code uses their
// attributes in, take for their attributes: the compiler looks them up from that module.
public protocol ClientLooksUp {}

extension ClientLooksUp {
    public subscript(dynamicMember name: String) -> Int {
        name.count
    }
}

public protocol ClientCalls {}

extension ClientCalls {
    public func dynamicallyCall(withArguments values: [Int]) -> Int {
        values.count
    }
}

public protocol ClientBuilds {}

extension ClientBuilds {
    public static func buildBlock(_ parts: Int...) -> Int {
        parts.count
    }
}

open class ClientMarker {
    public init() {}

    public subscript(dynamicMember name: String) -> Int {
        name.count
    }
}

// A wrapper's initializers the compiler requires to be as accessible as it: `init(wrappedValue:)`, and the one that
// takes no argument, which gives a property another module wraps without a value its first value.
@propertyWrapper
public struct Counted {
    public var wrappedValue: Int

    public init(wrappedValue: Int) {
        self.wrappedValue = wrappedValue
    }

    public init() {
        wrappedValue = 0
    }

    public init(start: Int = 0, step: Int) { // expect: redundant-public public initializer 'init(start:step:)'
        wrappedValue = start + step
    }
}

@Joined
func joined() -> String {
    "a"
    "b"
}

func useCompilerCalled() {
    _ = Lookup().anything + joined().count + Counted().wrappedValue + Counted(step: 1).wrappedValue
}
