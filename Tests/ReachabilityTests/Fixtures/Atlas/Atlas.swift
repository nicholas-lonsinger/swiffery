// Types `AtlasReader` declares variables of without naming them, through `AtlasMaking`.

public struct Route {
    public init() {}
}

public final class Chart {
    public init() {}
}

public enum Bearing {
    case north
}

public protocol Plotted {}

extension Route: Plotted {}
