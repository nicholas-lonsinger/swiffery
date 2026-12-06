open class Vehicle {
    // Runs as `Car`'s inherited initializer.
    public init(wheels: Int) {}
}

public final class Car: Vehicle {}

open class Part {
    // Runs as the implicit `super.init()` of `Bolt`'s initializer.
    public init() {}
}

public final class Bolt: Part {
    public init(size: Int) {}
}

open class Top {
    public init() {} // expect: unused initializer 'init()'

    public init(x: Int) {}
}

public final class Leaf: Top {
    public init(k: Int) {
        super.init(x: k)
    }
}
