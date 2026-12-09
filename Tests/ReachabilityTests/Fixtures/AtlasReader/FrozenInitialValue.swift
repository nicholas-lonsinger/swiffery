import Atlas // expect: undecided-import import of 'Atlas'
import AtlasMaking

// The initial value of a `@frozen` type's property is inlined code.
// swiffery:ignore - writes a closure in a frozen type's initial value
@frozen public struct Frame {
    public var count: Int = {
        let route = makeRoute()
        _ = route
        return 0
    }()
}
