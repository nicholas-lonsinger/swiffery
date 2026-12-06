import Testing

@testable import IndexStoreReader

struct ToolchainTests {
    @Test func aFailedRunCarriesItsStandardError() throws {
        let result = try Toolchain.run(Toolchain.swiftcOnPath(), ["-no-such-option"])
        #expect(result.status != 0)
        #expect(result.failure.contains("-no-such-option"))
    }
}
