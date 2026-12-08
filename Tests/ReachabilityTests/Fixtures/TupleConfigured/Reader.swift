import Catalog
import CatalogExtras
import Outside

// In one compilation `configuredPair` is this module's tuple; in the other, the dependency's `Genre`, whose `rawValue`
// needs `Catalog`.
// swiffery:ignore - reads a member of `Catalog`'s type on a dependency's global in one of its compilations
func configuredRawValue() -> String {
    takesGenre(favoriteGenre())
    return configuredPair.rawValue // expect: unjudged member 'rawValue' of a value whose declaration differs between the compilations of its file
}
