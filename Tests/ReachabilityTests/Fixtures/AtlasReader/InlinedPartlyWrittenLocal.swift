import Atlas // expect: undecided-import import of 'Atlas'
import AtlasMaking

// `Optional` is written, its argument inferred: the store records no local variable's type.
// swiffery:ignore - declares a local of a type written in part in inlined code
@inlinable public func inlinedOptionalRoute() -> Int {
    let route: Optional = maybeRoute()
    _ = route
    return 0
}
