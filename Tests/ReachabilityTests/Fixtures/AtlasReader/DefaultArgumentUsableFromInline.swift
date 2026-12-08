import Atlas
import AtlasMaking

// swiffery:ignore - declares a local of an inferred type in a usable-from-inline function's default argument
@usableFromInline func usableStops(count: Int = { let route = makeRoute(); _ = route; return 1 }()) -> Int { // expect: unjudged closure in code inlined into other modules, whose type the store does not record // expect: unjudged local variable 'route' in code inlined into other modules, whose type the store does not record
    count
}
