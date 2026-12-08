import LedgerConformances // expect: unused-import import of 'LedgerConformances'
import LedgerMaking

// `Making.Made` has no requirement, so its type witness, `Entry`, uses no conformance.
// swiffery:ignore - declares a conformance whose unconstrained type witness another file's witness infers
extension Maker: Making {}
