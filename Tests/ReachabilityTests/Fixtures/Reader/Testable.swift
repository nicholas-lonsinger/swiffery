@testable import Catalog
@testable import CatalogExtras

// swiffery:ignore - names internal members, one an extension in another module adds
func testable() -> String {
    "\(catalogSize())" + Book().internalSummary()
}
