import Atlas
import AtlasMaking

// `Leg` is `AtlasMaking`'s; its argument, `Route`, needs `Atlas`.
// swiffery:ignore - declares a property of an inferred generic type
struct Voyage {
    let leg = makeLeg()
}
