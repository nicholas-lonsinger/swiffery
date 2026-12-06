import Library

// Only the test module depends on this module, so what the tests reach here is not listed as reached only by tests.
public func makeFixture() -> Fixture {
    Fixture()
}

public func unusedFake() {} // expect: unused function 'unusedFake()'
