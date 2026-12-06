import Catalog
import CatalogExtras
import CatalogOperators

// swiffery:ignore - uses an operator `CatalogOperators` declares, whose use the store does not record
func combined() -> Book {
    makeBook() <+> makeBook()
}
