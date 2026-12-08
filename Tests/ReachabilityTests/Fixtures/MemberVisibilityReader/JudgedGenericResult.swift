import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// `UnjudgedGenericResult` with the type of the generic function's result written.
// swiffery:ignore - reads a member the compiler synthesizes on a local whose type is written
private func seasonName() -> String {
    let season: Season = identity(Season.spring)
    return season.rawValue
}
