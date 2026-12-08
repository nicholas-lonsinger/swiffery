import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// A closure that is a default argument's whole value has the parameter's type, `() -> Any`, which the code writes.
// swiffery:ignore - writes a closure in a default argument
public func plan(_ make: () -> Any = { makeRoute() }) -> Any {
    make()
}
