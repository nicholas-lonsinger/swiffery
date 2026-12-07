import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes on a global and a property
func propertySeasonNames() -> String {
    currentSeason.rawValue + SeasonHolder().season.rawValue
}

extension SeasonHolder {
    // swiffery:ignore - reads a member the compiler synthesizes on a property of `self`
    var seasonName: String {
        season.rawValue
    }
}
