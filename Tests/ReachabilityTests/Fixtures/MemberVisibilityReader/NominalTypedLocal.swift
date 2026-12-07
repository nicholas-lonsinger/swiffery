import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes on a local whose type is written
func localSeasonName() -> String {
    let season: Season = .spring
    return season.rawValue
}
