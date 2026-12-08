import Atlas
import AtlasMaking

// swiffery:ignore - declares a local of an inferred type in a public enum case's default argument
public enum Excursions {
    case leg(stops: Int = { let route = makeRoute(); _ = route; return 1 }()) // expect: unjudged closure in code inlined into other modules, whose type the store does not record // expect: unjudged local variable 'route' in code inlined into other modules, whose type the store does not record
}
