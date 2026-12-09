import Atlas // expect: undecided-import import of 'Atlas'
import AtlasMaking

// swiffery:ignore - declares a local of an inferred type in a public enum case's default argument
public enum Excursions {
    case leg(stops: Int = { let route = makeRoute(); _ = route; return 1 }())
}
