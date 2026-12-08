import Ledger
import LedgerConformances
import LedgerProtocols

// A public associated type's requirements use the conformances of the types they name.
// swiffery:ignore - declares an associated type whose requirement names a conformance
public protocol Catalogued {
    // swiffery:ignore - names a conformance in its requirement
    associatedtype Item where Item == Shelf<Entry>
}
