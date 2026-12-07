import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// With MemberImportVisibility, the `encode(to:)` the compiler synthesizes for `Almanac`'s superclass of
// `AlmanacExtras`'s class needs `Almanac`, which the file names nothing else of.
// swiffery:ignore - calls a method the compiler synthesizes for a superclass
func encodeFolio(to encoder: any Encoder) throws {
    try makeFolio().encode(to: encoder)
}
