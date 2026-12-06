import CatalogExtras

// Loads `CatalogExtras`, so that only the visibility MemberImportVisibility asks for needs `App.swift`'s import.
// swiffery:ignore - names a function of `CatalogExtras`
func useExtras() {
    _ = favoriteGenre()
}
