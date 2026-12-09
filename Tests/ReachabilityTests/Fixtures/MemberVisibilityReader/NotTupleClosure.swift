import Catalog // expect: undecided-import import of 'Catalog'
import CatalogExtras

// swiffery:ignore - reads a member of `Catalog`'s type on a closure parameter that shadows a tuple parameter
func closureRawValues(pair: (rawValue: String, count: Int)) -> [String] {
    [favoriteGenre()].map { pair in pair.rawValue }
}
