import Atlas // expect: undecided-import import of 'Atlas'
import AtlasMaking

// The store records no local variable's type; with `Atlas`, it needs the import.
// swiffery:ignore - declares a local of an inferred type in inlined code
@inlinable public func inlinedRoute() -> Int {
    let route = makeRoute()
    _ = route
    return 0
}
