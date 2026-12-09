import Catalog // expect: undecided-import import of 'Catalog'

// swiffery:ignore - reads a member of `Catalog`'s type through a key path to a property wrapper's projection
func projectionKeyPathRawValues(_ holders: [ProjectingHolder]) -> [String] {
    holders.map(\ProjectingHolder.$pair.rawValue)
}
