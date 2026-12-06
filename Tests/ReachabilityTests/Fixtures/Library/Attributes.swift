// A wrapped property's accessors read `wrappedValue`, and its `$` name `projectedValue`; the store records neither.
@propertyWrapper
public struct Clamped {
    public var wrappedValue: Int

    public var projectedValue: Int {
        wrappedValue * 2
    }

    public init(wrappedValue: Int) {
        self.wrappedValue = wrappedValue
    }

    public func unrelated() {} // expect: unused instance method 'unrelated()'

    // The compiler calls none of these, whatever their parameters are named.
    public init(wrappedValue: Int, limit: Int) { // expect: unused initializer 'init(wrappedValue:limit:)'
        self.wrappedValue = min(wrappedValue, limit)
    }

    public func reset(projectedValue: Int) -> Int { // expect: unused instance method 'reset(projectedValue:)'
        projectedValue
    }
}

public struct Volume {
    @Clamped public var level = 3

    public init() {}
}

// A wrapper of a class's property can read it through the enclosing instance instead.
@propertyWrapper
public struct Tracked<Value> {
    @available(*, unavailable)
    public var wrappedValue: Value {
        get { fatalError() }
        set { fatalError() }
    }

    var stored: Value

    public init(wrappedValue: Value) {
        stored = wrappedValue
    }

    public static subscript<Instance: AnyObject>(
        _enclosingInstance instance: Instance,
        wrapped wrappedKeyPath: ReferenceWritableKeyPath<Instance, Value>,
        storage storageKeyPath: ReferenceWritableKeyPath<Instance, Self>
    ) -> Value {
        get { instance[keyPath: storageKeyPath].stored }
        set { instance[keyPath: storageKeyPath].stored = newValue }
    }
}

public final class Model {
    @Tracked public var count = 0

    public init() {}
}

// Calling a value of the type calls `dynamicallyCall`; the store records no use of it.
@dynamicCallable
public struct Adder {
    public init() {}

    public func dynamicallyCall(withArguments values: [Int]) -> Int {
        values.reduce(0, +)
    }

    public func dynamicallyCall(withKeywordArguments pairs: KeyValuePairs<String, Int>) -> Int {
        pairs.count
    }
}
