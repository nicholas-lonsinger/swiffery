import LedgerConformances
import LedgerMaking
import LedgerProtocols

// A conformance an extension declares, used in an inlined body that names nothing of its module: deleting
// `import LedgerConformances` makes `swiftc` warn.
// swiffery:ignore - uses a conformance in an inlined body
@inlinable public func labelEntry() {
    useLabeled(makeEntry())
}
