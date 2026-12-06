public func xctestOnly() -> Int { // expect: tests-or-debug function 'xctestOnly()'
    1
}

public func swiftTestingOnly() -> Int { // expect: tests-or-debug function 'swiftTestingOnly()'
    2
}

public struct Fixture { // expect: tests-or-debug struct 'Fixture'
    public init() {}

    public func value() -> Int {
        3
    }

    public func unusedEvenByTests() {} // expect: unused instance method 'unusedEvenByTests()'
}
