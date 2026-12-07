import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// With MemberImportVisibility, `rawValue` needs `Almanac`, which the file names nothing else of.
// swiffery:ignore - reads a member the compiler synthesizes on the results of a function and a method
func resultSeasonNames() -> String {
    firstSeason().rawValue + SeasonHolder().nextSeason().rawValue
}
