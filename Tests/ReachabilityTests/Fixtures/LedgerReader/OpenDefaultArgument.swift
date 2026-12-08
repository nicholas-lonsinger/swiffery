import LedgerConformances
import LedgerMaking
import LedgerProtocols

// swiffery:ignore - the class of the method below
open class Filer {
    // swiffery:ignore - uses a conformance in an open method's default argument
    open func file(_ item: any Labeled = makeEntry()) {}
}
