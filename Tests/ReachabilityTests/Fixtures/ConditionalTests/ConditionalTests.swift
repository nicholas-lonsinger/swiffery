import Testing

@testable import Conditional

@Test func conditional() {
    usedOnlyByTests()
    usedOnlyByTestsAndNamedInTests()
    #if os(FreeBSD)
    usedOnlyByTestsAndNamedInTests()
    #endif
    #if DEBUG
    debugOnlyUsedByTests()
    #endif
    #if DEBUG || NEVER_SET
    maybeShipping()
    #endif
}
