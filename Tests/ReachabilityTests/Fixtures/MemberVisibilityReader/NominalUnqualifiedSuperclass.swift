import Almanac
import AlmanacExtras
import Catalog // expect: unused-import import of 'Catalog'

// With MemberImportVisibility, the `encode(to:)` the compiler synthesizes for `Almanac`'s superclass of
// `AlmanacExtras`'s class needs `Almanac`, which the file names nothing else of.
// swiffery:ignore - calls a method the compiler synthesizes for a superclass, on implicit `self`
final class Binder: Folio {
    func save(to encoder: any Encoder) throws {
        try encode(to: encoder)
    }
}
