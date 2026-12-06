import Catalog
import CatalogExtras
import CatalogNesting

// The synthesized initializer's USR names `Catalog`, whose type `CatalogNesting` nests `Format` in.
// swiffery:ignore - names a synthesized initializer of a type `CatalogNesting` nests in `Catalog`'s
func nested() {
    takesFormat(.init(rawValue: "paper")!)
}
