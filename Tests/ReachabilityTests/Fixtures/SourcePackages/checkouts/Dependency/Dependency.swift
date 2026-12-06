public protocol Describing {
    func describe() -> String
}

open class Job {
    public init() {}

    open func run() {}
}

public func unusedInADependency() {}
