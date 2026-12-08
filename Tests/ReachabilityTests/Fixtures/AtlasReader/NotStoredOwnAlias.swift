import AtlasMaking // expect: unused-import import of 'AtlasMaking'

// The type is spelled `Waypoint`, this module's own typealias: `swiftc` needs no import of `Atlas`, which the file
// does not import, and the import of `AtlasMaking` serves nothing.
// swiffery:ignore - declares a property of a type inferred through this module's typealias
struct Trailhead {
    let waypoint = makeWaypoint()
}
