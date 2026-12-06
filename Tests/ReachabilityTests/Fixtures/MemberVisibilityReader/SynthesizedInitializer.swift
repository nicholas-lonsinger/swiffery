import Catalog
import CatalogExtras

// The store records the call of a synthesized `init(rawValue:)`, which no record defines.
// swiffery:ignore - names a synthesized initializer of `Catalog`'s type only
func synthesizedInitializer() {
    takesGenre(.init(rawValue: "novel")!)
}
