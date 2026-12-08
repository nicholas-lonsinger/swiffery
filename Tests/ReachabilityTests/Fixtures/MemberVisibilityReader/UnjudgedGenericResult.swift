import Almanac
import Catalog

// The code writes no type of the generic function's result.
// swiffery:ignore - reads a member the compiler synthesizes on a generic function's result
private func seasonName() -> String {
    let season = identity(Season.spring)
    return season.rawValue // expect: unjudged member 'rawValue' of a value whose type is not written, until the type is written
}
