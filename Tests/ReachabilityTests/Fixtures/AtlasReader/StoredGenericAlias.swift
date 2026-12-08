import Atlas
import AtlasMaking
import AtlasNaming

// `Stops<Route>` needs `AtlasNaming` for `Stops` and `Atlas` for its argument.
// swiffery:ignore - declares a property of a type inferred through a generic typealias
struct Timetable {
    let stops = makeStops()
}
