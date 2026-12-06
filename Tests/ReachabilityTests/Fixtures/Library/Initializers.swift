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

open class Gear {
    public init(teeth: Int) {}
}

open class Wheel: Gear {
    // Runs as the implicit `super.init()` of `Spur`'s initializer, which builds a `Gear` without delegating.
    public init() {
        super.init(teeth: 1)
    }
}

public final class Spur: Wheel {
    public init(size: Int) {
        let spare = Gear(teeth: size)
        _ = spare
    }
}

open class Frame {
    // Runs as the initializer a class declared in a body inherits.
    public init() {}
}

open class Pane {
    // Runs as the implicit `super.init()` of an initializer a class declared in a body writes.
    public init() {}
}

open class Sheet {
    public init() {} // expect: unused initializer 'init()'

    public init(margin: Int) {}
}

public func buildLocalSubclasses() -> Int {
    class Window: Frame {}
    class Split: Pane {
        init(size: Int) {}
    }
    class Page: Sheet {
        init(size: Int) {
            super.init(margin: size)
        }
    }
    _ = (Window(), Split(size: 1), Page(size: 2))
    return 1
}
