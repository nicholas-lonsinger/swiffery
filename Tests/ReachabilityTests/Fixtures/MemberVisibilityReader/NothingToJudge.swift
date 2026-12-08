import Almanac

// The file names `Almanac`'s type, so no import is left to judge, and what the scan cannot judge is not listed.
// swiffery:ignore - reads a member the compiler synthesizes on a closure's shorthand parameter
func almanacSeasonNames() -> [String] {
    [Season.spring].map { $0.rawValue }
}
