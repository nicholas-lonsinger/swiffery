public protocol Describing {
    func describe() -> String
}

open class Job {
    public init() {}

    open func run() {}
}

public func unusedInADependency() {}

public struct Keyed<Key: RawRepresentable> where Key.RawValue: Hashable {}

public struct Described<Base: Sequence> where Base.Element: Sequence, Base.Element.Element: Describing {}

@resultBuilder
public enum Summing {
    public static func buildBlock(_ parts: Int...) -> Int {
        parts.reduce(0, +)
    }
}
