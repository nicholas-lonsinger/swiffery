import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes on parameters
func seasonNames(_ season: Season, _ other: inout Season) -> String {
    season.rawValue + other.rawValue
}
