import Catalog
import CatalogExports
import CatalogExtras
import CatalogFoundation

// swiffery:ignore - names a symbol of each module that other files import without using
func useEach() -> String {
    takesBook(makeBook())
    return makeBook().summary() + exportedBook().summary() + foundationNote()
}
