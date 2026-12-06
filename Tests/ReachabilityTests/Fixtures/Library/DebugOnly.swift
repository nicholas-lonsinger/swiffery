public func runDebugHooks() {
    #if DEBUG
    installHook()
    #endif
}

#if DEBUG
// A debug build compiles these and a release build does not, so none of them is listed as reached only by tests.
func installHook() {
    hookHelper()
}

public func testHook() {}

func unusedHook() {} // expect: unused function 'unusedHook()'
#endif

// A release build compiles this, and only code it does not compile reaches it.
func hookHelper() {} // expect: test-only function 'hookHelper()'

public struct Settings {
    public init() {}

    #if DEBUG
    public func dump() -> Int {
        dumpFormat()
    }
    #endif
}

func dumpFormat() -> Int { // expect: test-only function 'dumpFormat()'
    1
}

// Whether a release build compiles this depends on more than `DEBUG`.
#if DEBUG || TESTING
public func maybeShips() -> Int { // expect: test-only function 'maybeShips()'
    2
}
#endif

public func describeBuild() -> String {
    #if DEBUG
    buildName(debug: true)
    #else
    buildName(debug: false)
    #endif
}

// A release build compiles the `#else` above in place of the `#if DEBUG`, and the store records neither what the
// `#else` uses nor whether it uses this, so it is not listed.
func buildName(debug: Bool) -> String {
    debug ? "debug" : "release"
}

// Only top-level code a release build leaves out calls it.
public func debugToolHook() -> Int { // expect: test-only function 'debugToolHook()'
    3
}
