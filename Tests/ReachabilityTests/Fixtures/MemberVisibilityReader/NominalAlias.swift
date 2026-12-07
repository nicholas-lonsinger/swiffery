import Almanac
import AlmanacExtras
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads members the compiler synthesizes for a type through a typealias
func seasonalName(_ season: Seasonal) -> String {
    season.rawValue + "\(Seasonal.allCases.count)"
}
