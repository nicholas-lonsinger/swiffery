// A file with top-level code is its program's entry point, whatever it is named, and its top-level variables'
// initializers run in order with that code.
let warmedUp = scriptWarmUp()
print("script")

func scriptWarmUp() -> Int {
    1
}

#if os(FreeBSD)
import CommandCore

coreNamedOnAnotherOS()
#endif
