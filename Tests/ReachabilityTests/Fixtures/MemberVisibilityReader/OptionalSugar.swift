import Catalog
import CatalogExtras

// With MemberImportVisibility, `Book?(isbn:)` needs the module of the extension that declares the initializer, which
// the store records no reference to.
// swiffery:ignore - calls an initializer `CatalogExtras` declares through optional sugar
func bookNumbered() -> Book? {
    Book?(isbn: "1")
}
