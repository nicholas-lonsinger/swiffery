import Catalog
import CatalogConformances

// The store records no use of `CatalogConformances`, whose conformance the call needs loaded.
// swiffery:ignore - uses a conformance only
func titled() -> String {
    title(of: makeBook())
}
