import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes on a type passed as a value
func caseCount(_ type: Season.Type) -> Int {
    type.allCases.count
}
