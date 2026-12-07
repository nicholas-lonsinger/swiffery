// Members nothing calls that an override the program keeps needs to compile: a member written `override` does not
// compile without the member it overrides.

// The override is kept as the witness of a requirement the program calls.
protocol Copying {
    func copied() -> Self
}

class Original {
    func copied() -> Original {
        Original()
    }
}

final class Copy: Original, Copying {
    override func copied() -> Copy {
        Copy()
    }
}

// Each override is called on the subclass.
class Shape {
    var label = ""

    init() {}

    init(sides: Int) {
        _ = sides
    }

    var area: Int {
        0
    }

    subscript(index: Int) -> Int {
        index
    }

    class func make() -> Shape {
        Shape()
    }

    func draw() {}
}

final class Square: Shape {
    override var label: String {
        didSet {}
    }

    override init(sides: Int) {
        super.init()
        _ = sides
    }

    override var area: Int {
        4
    }

    override subscript(index: Int) -> Int {
        index * 2
    }

    override class func make() -> Shape {
        Square(sides: 4)
    }

    override func draw() {}
}

// An override of an override: each needs the one it overrides.
class Ancestor {
    func inherited() {}
}

class Parent: Ancestor {
    override func inherited() {}
}

final class Child: Parent {
    override func inherited() {}
}

// A protocol's member written `override` needs the requirement it restates.
protocol Named {
    var name: String { get }
}

protocol Titled: Named {
    override var name: String { get }
}

struct Book: Titled {
    let name: String
}

func title(_ titled: some Titled) -> String {
    titled.name
}

// The requirement an override witnesses is not what it needs to compile.
protocol Resettable {
    func reset() // expect: unused instance method 'reset()'
}

class Machine {
    func reset() {}
}

final class Robot: Machine, Resettable {
    override func reset() {}
}

// An override nothing keeps goes with the member it overrides.
class Plain {
    func overriddenOnly() {} // expect: unused instance method 'overriddenOnly()'
}

final class PlainSub: Plain {
    override func overriddenOnly() {} // expect: unused instance method 'overriddenOnly()'
}

// A `required` initializer written without `override` compiles without the superclass's.
class Requiring {
    init() {}

    required init(value: Int) { // expect: unused initializer 'init(value:)'
        _ = value
    }
}

final class Required: Requiring {
    required init(value: Int) {
        super.init()
        _ = value
    }
}

func overriddenMembers() {
    _ = (Copy() as any Copying).copied()
    let square = Square(sides: 4)
    square.label = "square"
    square.draw()
    _ = (square.area, square[1], Square.make())
    Child().inherited()
    _ = title(Book(name: "title"))
    Robot().reset()
    _ = PlainSub()
    _ = Required(value: 1)
}
