import Atlas
import AtlasMaking

// The closure is called, so its type, `() -> Route`, is not the parameter's.
// swiffery:ignore - writes a closure of an inferred type in a public function's default argument
public func plannedRoute(_ route: Any = { makeRoute() }()) -> Any { // expect: unjudged closure in code inlined into other modules, whose type the store does not record
    route
}
