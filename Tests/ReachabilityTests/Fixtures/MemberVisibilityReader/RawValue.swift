import Catalog
import CatalogExtras

// With MemberImportVisibility, a member needs its module imported; the store records no use of a synthesized
// `rawValue`.
// swiffery:ignore - names a synthesized member of `Catalog`'s type only
func rawValue() -> String {
    favoriteGenre().rawValue
}
