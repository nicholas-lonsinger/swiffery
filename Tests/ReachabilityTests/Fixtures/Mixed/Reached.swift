// Objective-C in a module with a Clang half can call a declaration through the generated header, of which the store
// records nothing.
public func mixedHelper() -> Int {
    1
}
