import Catalog
import CatalogExtras

// After `#endif`, `pair` is the local the compiled clause declares.
// swiffery:ignore - reads a member of `Catalog`'s type on a local that shadows a tuple parameter
func conditionalLocal(pair: (rawValue: String, count: Int)) -> String {
    #if DEBUG
    let pair = favoriteGenre()
    #endif
    return pair.rawValue // expect: unjudged member 'rawValue' of a name an #if block may rebind
}
