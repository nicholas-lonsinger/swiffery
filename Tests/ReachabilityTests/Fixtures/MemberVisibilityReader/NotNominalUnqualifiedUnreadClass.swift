import AlmanacExtras
import Catalog

// The store does not show the superclasses of `ManagedBuffer`, an extension of which could declare a conformance whose
// members the compiler synthesizes.
// swiffery:ignore - reads a member the compiler synthesizes for a class no record the scan reads defines
final class Ledger: ManagedBuffer<Int, Int> {
    func bareHash() -> Int {
        hashValue // expect: unjudged member 'hashValue' of a class the store does not show every superclass of
    }
}
