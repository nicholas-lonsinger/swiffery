import Library
import TestSupport
import Testing

@Suite struct FixtureTests {
    let fixture: Fixture

    // Only the code the macros generate calls the initializer.
    init() {
        fixture = makeFixture()
    }

    @Test func value() {
        #expect(fixture.value() == 3)
    }
}

@Test func freeStanding() {
    #expect(swiftTestingOnly() == 2)
}

@Test func debugHooks() {
    testHook()
    #expect(Settings().dump() + maybeShips() == 3)
}

func unusedTestHelper() {} // expect: unused function 'unusedTestHelper()'
