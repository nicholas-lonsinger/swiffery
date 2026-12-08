import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// A `public` method of an internal struct is as accessible as the struct.
// swiffery:ignore - declares a local of an inferred type in the default argument of an internal type's method
struct Dispatcher {
    public func dispatchedStops(count: Int = { let route = makeRoute(); _ = route; return 1 }()) -> Int {
        count
    }
}
