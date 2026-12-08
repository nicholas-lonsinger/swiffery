import Atlas
import AtlasMaking

// A `public` function's default argument is inlined code; the store records no local variable's type.
// swiffery:ignore - declares a local of an inferred type in a public function's default argument
public func plannedStops(count: Int = { let route = makeRoute(); _ = route; return 1 }()) -> Int { // expect: unjudged closure in code inlined into other modules, whose type the store does not record // expect: unjudged local variable 'route' in code inlined into other modules, whose type the store does not record
    count
}
