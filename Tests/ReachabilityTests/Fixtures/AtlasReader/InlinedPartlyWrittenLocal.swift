import Atlas
import AtlasMaking

// `Optional` is written, its argument inferred: the store records no local variable's type.
// swiffery:ignore - declares a local of a type written in part in inlined code
@inlinable public func inlinedOptionalRoute() -> Int {
    let route: Optional = maybeRoute() // expect: unjudged local variable 'route' in code inlined into other modules, whose type the store does not record
    _ = route
    return 0
}
