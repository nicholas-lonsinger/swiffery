import Testing

// This module compiles `Twin.swift` itself, as a test target can compile a file of the target it tests.
@Test func testsItsCopyOfTheTwin() {
    twinTested()
}
