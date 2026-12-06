public func xctestOnly() -> Int { // expect: test-only function 'xctestOnly()'
    1
}

public func swiftTestingOnly() -> Int { // expect: test-only function 'swiftTestingOnly()'
    2
}

public struct Fixture { // expect: test-only struct 'Fixture'
    public init() {}

    public func value() -> Int {
        3
    }

    public func unusedEvenByTests() {} // expect: unused instance method 'unusedEvenByTests()'
}
