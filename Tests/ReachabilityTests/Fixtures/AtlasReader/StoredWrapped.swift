import Atlas
import AtlasMaking

// swiffery:ignore - declares a wrapped property of an inferred type
struct Journal {
    @Logged var route = makeRoute()
}
