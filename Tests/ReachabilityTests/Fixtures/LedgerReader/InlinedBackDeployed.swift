import LedgerConformances
import LedgerMaking
import LedgerProtocols

// swiffery:ignore - the type of the method below
public struct Deployment {
    // swiffery:ignore - uses a conformance in a back-deployed body
    @available(macOS 10.15, *)
    @backDeployed(before: macOS 99)
    public func labelEntry() {
        useLabeled(makeEntry())
    }
}
