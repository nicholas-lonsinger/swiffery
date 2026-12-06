// The other modules use these through `Greeter`'s requirements, and name none of the witnesses.
public protocol Greeter {
    func greet() -> String
    func farewell() -> String
}

extension Greeter {
    // The default implementation an exported conformer takes.
    public func farewell() -> String {
        "bye"
    }
}

public struct English: Greeter {
    public init() {}

    public func greet() -> String {
        "hi"
    }
}

open class Speaker {
    public init() {}

    // The witness an exported subclass takes for a conformance it declares.
    public func greet() -> String {
        "hello"
    }
}

public final class Announcer: Speaker, Greeter {}

// A witness of a system protocol's requirement on an exported type.
public struct Named: CustomStringConvertible {
    public init() {}

    public var description: String {
        "named"
    }
}

// A type nothing outside the module can name gives its witnesses no access to keep.
struct Quiet: Greeter {
    public func greet() -> String { // expect: redundant-public public instance method 'greet()'
        ""
    }
}

func quiet() -> String {
    Quiet().greet()
}

open class Animal {
    public init() {}

    open func sound() -> String {
        ""
    }
}

public final class Dog: Animal {
    override public func sound() -> String {
        "woof"
    }
}

open class Vehicle {
    // An exported subclass inherits it, and another module calls the inherited initializer.
    public init(wheels: Int) {
        _ = wheels
    }
}

public final class Bike: Vehicle {}

// A subclass another module writes must write its required initializers.
open class Node {
    public required init() {}
}

func makeNode() -> Node {
    Node()
}

// The superclass of a class written `open` must be `open`.
open class Ancestor {}

enum Lineage {
    // swiffery:ignore - kept open for subclasses this repository does not hold
    open class Descendant: Ancestor {}
}
