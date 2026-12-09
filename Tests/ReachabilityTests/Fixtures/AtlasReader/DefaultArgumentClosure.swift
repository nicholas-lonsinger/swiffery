import Atlas // expect: undecided-import import of 'Atlas'
import AtlasMaking

// The closure is called, so its type, `() -> Route`, is not the parameter's.
// swiffery:ignore - writes a closure of an inferred type in a public function's default argument
public func plannedRoute(_ route: Any = { makeRoute() }()) -> Any {
    route
}
