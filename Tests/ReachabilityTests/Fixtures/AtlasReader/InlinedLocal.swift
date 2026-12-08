import Atlas
import AtlasMaking

// The store records no local variable's type; with `Atlas`, it needs the import.
// swiffery:ignore - declares a local of an inferred type in inlined code
@inlinable public func inlinedRoute() -> Int {
    let route = makeRoute() // expect: unjudged local variable 'route' in code inlined into other modules, whose type the store does not record
    _ = route
    return 0
}
