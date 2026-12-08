import Atlas
import AtlasMaking

// The initial value of a `@frozen` type's property is inlined code.
// swiffery:ignore - writes a closure in a frozen type's initial value
@frozen public struct Frame {
    public var count: Int = { // expect: unjudged closure in code inlined into other modules, whose type the store does not record
        let route = makeRoute() // expect: unjudged local variable 'route' in code inlined into other modules, whose type the store does not record
        _ = route
        return 0
    }()
}
