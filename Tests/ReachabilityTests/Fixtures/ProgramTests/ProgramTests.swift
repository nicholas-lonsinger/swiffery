@testable import Program
import ProgramCore
import Testing

@Test func helpers() {
    #expect(programOnlyTested() + coreOnlyTested() == 4)
}
