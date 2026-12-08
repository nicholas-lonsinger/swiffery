import Atlas
import AtlasNaming

// Values of `Atlas`'s types, some spelled through `AtlasNaming`'s typealiases, for `AtlasReader`, whose compilations
// load `Atlas` through this module.

public func makeRoute() -> Route {
    Route()
}

public func maybeRoute() -> Route? {
    nil
}

public func makeRoutes() -> [Route] {
    []
}

public func makeChart() -> Chart {
    Chart()
}

public func makeBearing() -> Bearing {
    .north
}

public func makePlotted() -> any Plotted {
    Route()
}

public func makePath() -> Path {
    Route()
}

public func makeCourse() -> Course {
    Route()
}

public func makeCount() -> Count {
    0
}

public func makeStops() -> Stops<Route> {
    []
}

public struct Leg<Stop> {}

public func makeLeg() -> Leg<Route> {
    Leg()
}

@propertyWrapper
public struct Logged<Value> {
    public var wrappedValue: Value

    public init(wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }
}
