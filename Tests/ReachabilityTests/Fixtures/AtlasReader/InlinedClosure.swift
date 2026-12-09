import Atlas // expect: undecided-import import of 'Atlas'
import AtlasMaking

// The store records no closure's type; `{ $0 }` is a `(Route) -> Route`, which needs `Atlas`.
// swiffery:ignore - writes a closure in inlined code
@inlinable public func inlinedRouteCount() -> Int {
    makeRoutes().map { $0 }.count
}
