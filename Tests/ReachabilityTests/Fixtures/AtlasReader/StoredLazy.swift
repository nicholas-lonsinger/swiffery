import Atlas
import AtlasMaking

// swiffery:ignore - declares a lazy property of an inferred type
struct Planner {
    lazy var route = makeRoute()
}
