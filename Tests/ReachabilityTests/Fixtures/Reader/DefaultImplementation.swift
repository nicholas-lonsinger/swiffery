import Catalog
import CatalogExtras

// The extension in `CatalogExtras` witnesses the requirement: the store records it at the conformance alone.
// swiffery:ignore - conforms through a default implementation
struct Report: Describing {}

// swiffery:ignore - calls the requirement
func describeReport() -> String {
    (Report() as any Describing).describe()
}
