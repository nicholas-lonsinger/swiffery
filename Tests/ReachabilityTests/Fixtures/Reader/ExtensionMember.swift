import Catalog
import CatalogExtras

// swiffery:ignore - names a member an extension in `CatalogExtras` adds to `Catalog`'s type
func extensionMember() -> String {
    makeBook().summary()
}
