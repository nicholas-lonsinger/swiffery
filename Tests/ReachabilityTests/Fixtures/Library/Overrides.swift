import Dependency

public protocol Shape {
    func area() -> Int
    func perimeter() -> Int // expect: unused instance method 'perimeter()'
}

public func totalArea(_ shapes: [any Shape]) -> Int {
    shapes.reduce(0) { $0 + $1.area() }
}

public struct Square: Shape {
    public init() {}

    public func area() -> Int {
        4
    }

    public func perimeter() -> Int { // expect: unused instance method 'perimeter()'
        8
    }
}

public struct Circle: Shape { // expect: unused struct 'Circle'
    public func area() -> Int {
        3
    }

    public func perimeter() -> Int {
        6
    }
}

// The witnesses are written apart from the conformance that links them to their requirements.
public struct Triangle {
    public init() {}

    public func area() -> Int {
        2
    }

    public func perimeter() -> Int { // expect: unused instance method 'perimeter()'
        9
    }
}

extension Triangle: Shape {}

open class Animal {
    public init() {}

    open func speak() -> String {
        ""
    }
}

public final class Dog: Animal {
    override public func speak() -> String {
        "woof"
    }
}

public final class Cat: Animal { // expect: unused class 'Cat'
    override public func speak() -> String {
        "meow"
    }
}

// `Describing` and `Job` are declared in a package dependency, outside the analyzed code.
public struct Report: Describing {
    public init() {}

    public func describe() -> String {
        "report"
    }
}

public final class Cleanup: Job {
    override public func run() {}
}
