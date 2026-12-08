import Catalog
import CatalogExtras

let conditionalPair: (rawValue: String, count: Int) = ("a", 1) // expect: unused global variable 'conditionalPair'

// After `#endif`, `conditionalPair` is the local the compiled clause declares.
// swiffery:ignore - reads a member of `Catalog`'s type on a local that shadows a tuple global
func conditionalGlobal() -> String {
    #if DEBUG
    let conditionalPair = favoriteGenre()
    #endif
    return conditionalPair.rawValue // expect: unjudged member 'rawValue' of a name an #if block may rebind
}
