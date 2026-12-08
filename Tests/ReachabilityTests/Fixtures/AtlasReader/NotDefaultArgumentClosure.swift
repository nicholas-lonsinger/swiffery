import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// A default argument's closure needs no import.
// swiffery:ignore - writes a closure in a default argument
public func plan(_ make: () -> Any = { makeRoute() }) -> Any {
    make()
}
