import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// `UnjudgedShorthand` with the type of the closure's parameter written.
// swiffery:ignore - reads a member the compiler synthesizes on a closure's parameter whose type is written
private func seasonNames() -> [String] {
    seasons.map { (season: Season) in season.rawValue }
}
