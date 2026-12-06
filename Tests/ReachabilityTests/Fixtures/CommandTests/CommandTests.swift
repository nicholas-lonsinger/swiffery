@testable import Command
import CommandCore
import Testing

@Test func command() {
    #expect(commandOnlyTested() + commandCoreOnlyTested() == 3)
}
