import Atlas

// A typealias of this module, through which `NotStoredOwnAlias` declares a property of `Atlas`'s type.
typealias Waypoint = Route

func makeWaypoint() -> Waypoint {
    Route()
}
