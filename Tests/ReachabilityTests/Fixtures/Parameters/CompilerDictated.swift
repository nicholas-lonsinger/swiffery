import Dependency

// The compiler calls these by name for an attribute of their type, so the attribute decides their signatures.
@propertyWrapper
struct Defaulted {
    var wrappedValue: Int

    var projectedValue: Defaulted {
        self
    }

    init(wrappedValue: Int) {
        self.wrappedValue = 0
    }

    init(projectedValue other: Defaulted) {
        wrappedValue = 1
    }

    func reset(to value: Int) {} // expect: parameter 'value' of 'reset(to:)'
}

@propertyWrapper
struct Logged<Value> {
    @available(*, unavailable)
    var wrappedValue: Value {
        get { fatalError() }
        set { fatalError() }
    }

    var stored: Value

    init(wrappedValue: Value) {
        stored = wrappedValue
    }

    static subscript<Instance: AnyObject>(
        _enclosingInstance instance: Instance,
        wrapped wrappedKeyPath: ReferenceWritableKeyPath<Instance, Value>,
        storage storageKeyPath: ReferenceWritableKeyPath<Instance, Self>
    ) -> Value {
        get { instance[keyPath: storageKeyPath].stored }
        set { instance[keyPath: storageKeyPath].stored = newValue }
    }

    @available(*, unavailable)
    var projectedValue: Int {
        fatalError()
    }

    static subscript<Instance: AnyObject>(
        _enclosingInstance instance: Instance,
        projected projectedKeyPath: KeyPath<Instance, Int>,
        storage storageKeyPath: ReferenceWritableKeyPath<Instance, Self>
    ) -> Int {
        7
    }
}

final class Account {
    @Logged var balance = 0
}

// Its wrapper's initializers run on every call, whatever the body reads. Private: for an internal one, swiftc 6.4.3
// on Windows fails the module, which has the wrapped parameter's projection initializer in its IR and not in its TBD.
private func settle(@Defaulted amount: Int) -> Int {
    5
}

func settleBoth(_ defaulted: Defaulted) -> Int {
    settle(amount: 4) + settle($amount: defaulted)
}

@dynamicCallable
struct Constant {
    func dynamicallyCall(withArguments values: [Int]) -> Int {
        1
    }
}

@dynamicMemberLookup
struct Fields {
    subscript(dynamicMember member: String) -> Int {
        2
    }
}

@resultBuilder
enum Count {
    static func buildBlock(_ parts: Int...) -> Int {
        3
    }

    static func buildExpression(_ part: Int) -> Int {
        4
    }
}

extension Count {
    static func buildOptional(_ part: Int?) -> Int {
        5
    }
}

@Count func counted(_ flag: Bool) -> Int {
    1
    if flag {
        2
    }
}

// A builder a dependency declares.
extension Summing {
    static func buildExpression(_ part: String) -> Int {
        10
    }
}

@Summing func summed() -> Int {
    "ten"
}

@propertyWrapper
struct Scaled {
    var wrappedValue: Int

    init(wrappedValue: Int, factor: Int) {
        self.wrappedValue = factor
    }
}

final class Settings {
    @Scaled(factor: 3) var level = 5
}

// The attribute reaches these types through a protocol and through a superclass.
@dynamicMemberLookup
protocol Lookup {}

extension Lookup {
    subscript(dynamicMember member: String) -> Int { // expect: unused subscript 'subscript(dynamicMember:)'
        member.count
    }
}

struct Record: Lookup {
    subscript(dynamicMember member: String) -> Int {
        1
    }
}

struct Spot {
    var x = 0
}

@dynamicMemberLookup
class Marker {
    subscript(dynamicMember member: String) -> Int { // expect: unused subscript 'subscript(dynamicMember:)'
        member.count
    }
}

final class Pin: Marker {
    subscript(dynamicMember member: KeyPath<Spot, Int>) -> Int {
        2
    }
}

// The attribute decides, not the name.
struct Plain {
    func dynamicallyCall(withArguments values: [Int]) -> Int { // expect: parameter 'values' of 'dynamicallyCall(withArguments:)'
        6
    }
}
