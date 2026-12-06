import Catalog
internal import CatalogExtras

// swiffery:ignore - names a member of a first-party module
public func resilientSummary() -> String {
    makeBook().summary()
}
