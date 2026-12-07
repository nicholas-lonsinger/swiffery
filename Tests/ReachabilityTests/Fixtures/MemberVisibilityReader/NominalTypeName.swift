import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes on a type the code names, qualified or not
func seasonCount() -> Int {
    Season.allCases.count + Almanac.Season.allCases.count
}
