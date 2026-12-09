import Almanac // expect: undecided-import import of 'Almanac'
import AlmanacExtras // expect: undecided-import import of 'AlmanacExtras'
import Catalog // expect: undecided-import import of 'Catalog'

// In a key path the store records no dynamic member subscript, and nothing at `rawValue`, `Almanac`'s.
// swiffery:ignore - names a member the compiler synthesizes through a dynamic member subscript in a key path
func lensRawValuePath() -> AnyKeyPath {
    \SeasonLens.rawValue
}
