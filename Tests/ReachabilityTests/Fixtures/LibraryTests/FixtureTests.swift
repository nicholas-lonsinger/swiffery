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

// The arguments supply the parameter, through the call the macro writes.
@Test(arguments: 0..<2)
func repeated(iteration: Int) {
    #expect(swiftTestingOnly() == 2)
}

@Test func freeStanding() {
    #expect(swiftTestingOnly() == 2)
}

func unusedTestHelper() {} // expect: unused function 'unusedTestHelper()'
