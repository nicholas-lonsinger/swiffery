import Observation

public struct Unreferenced { // expect: unused struct 'Unreferenced'
    func member() {}

    struct Nested {
        func deeper() {}
    }
}

extension Unreferenced {
    func extended() {}
}

public final class UnusedClass {} // expect: unused class 'UnusedClass'

public enum UnusedEnum {} // expect: unused enum 'UnusedEnum'

public protocol UnusedProtocol {} // expect: unused protocol 'UnusedProtocol'

public typealias UnusedAlias = Int // expect: unused typealias 'UnusedAlias'

public var unusedGlobal = 0 // expect: unused global variable 'unusedGlobal'

public func unusedFunction(_ value: Int) {} // expect: unused function 'unusedFunction(_:)'

public struct Kinds {
    public init() {}

    public init(value: Int) {} // expect: unused initializer 'init(value:)'

    public func method() {} // expect: unused instance method 'method()'

    public static func staticMethod() {} // expect: unused static method 'staticMethod()'

    public var property: Int { // expect: unused instance property 'property'
        0
    }

    public static let staticProperty = 0 // expect: unused static property 'staticProperty'

    public subscript(index: Int) -> Int { // expect: unused subscript 'subscript(_:)'
        index
    }

    public static func + (lhs: Kinds, rhs: Kinds) -> Kinds { // expect: unused operator '+(_:_:)'
        lhs
    }

    public enum Choice {
        case picked
        case skipped // expect: unused enum case 'skipped'
    }

    public var choice: Choice {
        .picked
    }
}

public final class Classy {
    public init() {}

    public class func classMethod() {} // expect: unused class method 'classMethod()'

    public class var classProperty: Int { // expect: unused class property 'classProperty'
        0
    }
}

public protocol Container {
    associatedtype Item // expect: unused associated type 'Item'
}

// The macro's expansion is compiler-generated, and never listed.
@Observable
public final class Meter {
    public var level = 0

    public init() {}
}

public actor UnusedActor {} // expect: unused actor 'UnusedActor'
