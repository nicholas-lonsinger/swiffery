import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// In inlined code, a condition's binding and a loop's variable need no import.
// swiffery:ignore - binds values of inferred types in inlined code
@inlinable public func inlinedBindings() -> Int {
    if let route = maybeRoute() {
        _ = route
    }
    for route in makeRoutes() {
        _ = route
    }
    return 0
}
