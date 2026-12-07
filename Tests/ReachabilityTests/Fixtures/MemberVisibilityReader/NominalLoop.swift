import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes on the elements of an array
func loopSeasonNames() -> [String] {
    var names: [String] = []
    for season in seasons {
        names.append(season.rawValue)
    }
    return names
}
