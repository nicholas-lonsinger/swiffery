import Atlas
import AtlasMaking

// swiffery:ignore - declares an observed property of an inferred type
struct Tracker {
    var route = makeRoute() {
        didSet {}
    }
}
