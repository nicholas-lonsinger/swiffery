import Catalog

// `$pair` is the wrapper's projection, a `Genre`, where the store records the wrapped tuple.
// swiffery:ignore - reads a member of `Catalog`'s type on a property wrapper's projection
func projectionRawValue(_ holder: ProjectingHolder) -> String {
    holder.$pair.rawValue // expect: unjudged member 'rawValue' of a value whose type is not written, until the type is written
}
