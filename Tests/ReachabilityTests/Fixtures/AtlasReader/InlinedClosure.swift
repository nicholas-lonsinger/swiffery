import Atlas
import AtlasMaking

// The store records no closure's type; `{ $0 }` is a `(Route) -> Route`, which needs `Atlas`.
// swiffery:ignore - writes a closure in inlined code
@inlinable public func inlinedRouteCount() -> Int {
    makeRoutes().map { $0 }.count // expect: unjudged closure in code inlined into other modules, whose type the store does not record
}
