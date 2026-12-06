import Observation
import Watching

@Watched
public final class Gauge {
    // The expansion refers to it.
    public var reading = 0

    public init() {}
}

@Observable
public final class Meter {
    // Only a toolchain macro's expansion refers to it besides this module's code.
    public var reading = 0 // expect: redundant-public public instance property 'reading'

    public init() {}
}

public func readAll() -> Int {
    Gauge().reading + Meter().reading
}
