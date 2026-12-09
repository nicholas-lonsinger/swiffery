import Almanac // expect: undecided-import import of 'Almanac'
import AlmanacExtras
import Catalog // expect: undecided-import import of 'Catalog'

// `rawValue` is `Almanac`'s `Season`'s, which `Lens`'s `@dynamicMemberLookup` subscript reaches; the store records the
// subscript at the `.` and nothing at `rawValue`.
// swiffery:ignore - reads a member the compiler synthesizes through a dynamic member subscript
func lensRawValue() -> Lens<String> {
    seasonLens().rawValue
}
