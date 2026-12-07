import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes for a generic type
func tallyHash(_ tally: Tally<Season>) -> Int {
    tally.hashValue
}
