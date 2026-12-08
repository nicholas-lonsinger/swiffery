import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// An internal function's default argument is not inlined into other modules.
// swiffery:ignore - declares a local of an inferred type in an internal function's default argument
func internalStops(count: Int = { let route = makeRoute(); _ = route; return 1 }()) -> Int {
    count
}
