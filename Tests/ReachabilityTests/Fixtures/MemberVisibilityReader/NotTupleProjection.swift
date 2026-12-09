import Catalog // expect: undecided-import import of 'Catalog'

// `$pair` is the wrapper's projection, a `Genre`, where the store records the wrapped tuple.
// swiffery:ignore - reads a member of `Catalog`'s type on a property wrapper's projection
func projectionRawValue(_ holder: ProjectingHolder) -> String {
    holder.$pair.rawValue
}
