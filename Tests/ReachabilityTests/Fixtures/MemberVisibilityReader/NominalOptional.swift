import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes on an unwrapped optional
func optionalSeasonName() -> String? {
    if let season = maybeSeason() {
        return season.rawValue
    }
    return maybeSeason()?.rawValue
}
