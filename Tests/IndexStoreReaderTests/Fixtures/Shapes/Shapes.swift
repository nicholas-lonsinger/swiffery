public protocol Shape {
    var area: Double { get }
    func describe() -> String
}

public struct Square: Shape {
    public var side: Double

    public init(side: Double) {
        self.side = side
    }

    public var area: Double {
        side * side
    }

    public func describe() -> String {
        "square"
    }
}

open class Vehicle {
    public init() {}

    open func honk() -> String {
        "beep"
    }
}

public final class Truck: Vehicle {
    override public func honk() -> String {
        "HONK"
    }
}

public struct Counter {
    private var storage = 0

    public var value: Int {
        get { storage }
        set { storage = newValue }
    }

    public func fetch() async -> Int {
        storage
    }
}
