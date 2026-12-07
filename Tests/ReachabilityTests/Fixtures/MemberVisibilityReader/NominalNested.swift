import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads members the compiler synthesizes for a nested type
func monthNumber(_ month: Chapters.Month) -> Int {
    month.rawValue + Chapters.Month.allCases.count
}
