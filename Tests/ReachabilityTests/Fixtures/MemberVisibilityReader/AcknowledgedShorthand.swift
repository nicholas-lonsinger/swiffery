import Almanac
// Acknowledges that the scan cannot judge the import, and so lists nothing the file's code leaves unjudged.
import Catalog // swiffery:ignore - the scan cannot judge this file's imports

// swiffery:ignore - reads a member the compiler synthesizes on a closure's shorthand parameter
func acknowledgedSeasonNames() -> [String] {
    [Season.spring].map { $0.rawValue }
}
