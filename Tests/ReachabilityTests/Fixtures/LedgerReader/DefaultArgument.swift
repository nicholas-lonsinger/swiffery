import LedgerConformances
import LedgerMaking
import LedgerProtocols

// A default argument of a public function is inlined code.
// swiffery:ignore - uses a conformance in a default argument
public func file(_ item: any Labeled = makeEntry()) {}
