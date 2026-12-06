public protocol Describing {
    func describe() -> String
}

open class Job {
    public init() {}

    open func run() {}
}

public func unusedInADependency() {}

@resultBuilder
public enum Summing {
    public static func buildBlock(_ parts: Int...) -> Int {
        parts.reduce(0, +)
    }
}
