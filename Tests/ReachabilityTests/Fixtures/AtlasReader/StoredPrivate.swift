import Atlas
import AtlasMaking

// A struct's stored property, its type inferred from a call: deleting `import Atlas` makes `swiftc` warn.
// swiffery:ignore - declares a property of an inferred type
struct Itinerary {
    private let route = makeRoute()
}
