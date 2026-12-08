import Catalog

// Keeps `Catalog` loaded when `Exposed.swift` does not import it.
// swiffery:ignore - names a declaration of a first-party module
func catalogLoad() -> Genre {
    .novel
}
