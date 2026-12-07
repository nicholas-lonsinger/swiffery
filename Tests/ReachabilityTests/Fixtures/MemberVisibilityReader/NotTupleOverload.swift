import Catalog

// The store records which overload the call calls: the one that returns a `Genre`.
// swiffery:ignore - reads a member of `Catalog`'s type on the result of an overload
func overloadRawValue() -> String {
    let rawValue: String = shelvedGenre().rawValue
    return rawValue
}
