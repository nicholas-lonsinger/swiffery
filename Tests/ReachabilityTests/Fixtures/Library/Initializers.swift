open class Vehicle {
    // Runs as `Car`'s inherited initializer.
    public init(wheels: Int) {} // expect: parameter 'wheels' of 'init(wheels:)'
}

public final class Car: Vehicle {}

open class Part {
    // Runs as the implicit `super.init()` of `Bolt`'s initializer.
    public init() {}
}

public final class Bolt: Part {
    public init(size: Int) {} // expect: parameter 'size' of 'init(size:)'
}

open class Top {
    public init() {} // expect: unused initializer 'init()'

    public init(x: Int) {} // expect: parameter 'x' of 'init(x:)'
}

public final class Leaf: Top {
    public init(k: Int) {
        super.init(x: k)
    }
}

open class Gear {
    public init(teeth: Int) {} // expect: parameter 'teeth' of 'init(teeth:)'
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

    public init(margin: Int) {} // expect: parameter 'margin' of 'init(margin:)'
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
