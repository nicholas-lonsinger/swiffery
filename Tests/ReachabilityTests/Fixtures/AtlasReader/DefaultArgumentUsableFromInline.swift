import Atlas // expect: undecided-import import of 'Atlas'
import AtlasMaking

// swiffery:ignore - declares a local of an inferred type in a usable-from-inline function's default argument
@usableFromInline func usableStops(count: Int = { let route = makeRoute(); _ = route; return 1 }()) -> Int {
    count
}
