// Types whose members the compiler synthesizes, which `MemberVisibilityReader` names where the store records nothing.

public enum Season: String, CaseIterable {
    case spring
}

public typealias Seasonal = Season

public enum Chapters {
    public enum Month: Int, CaseIterable {
        case january
    }
}

public struct Tally<Element>: Hashable {}

public actor Clerk {}

open class Archive: Encodable {
    public init() {}
}

public struct Mark {
    public init() {}
}
