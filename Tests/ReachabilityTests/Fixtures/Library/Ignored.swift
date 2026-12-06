// swiffery:ignore - kept for a caller the store does not see
func ignoredButUnused() -> Int {
    helperOfIgnored()
}

func helperOfIgnored() -> Int {
    1
}

// Its ignored member keeps it alive.
struct HolderOfIgnored {
    // swiffery:ignore - reached by name at run time
    func keep() {}

    func notKept() {} // expect: unused instance method 'notKept()'
}

public func usedAnyway() {} // swiffery:ignore - the tool calls it // expect: superfluous-ignore

// swiffery:ignore:parameters value - kept for callers that pass it
public func usedWithIgnoredParameters(value: Int) {}

struct Steps { // expect: unused struct 'Steps'
    func run() {
        // swiffery:ignore - nothing here takes it // expect: unattached-directive
        print(1)
    }
}

// swiffery: ignore // expect: malformed-directive

#if NEVER_SET
// swiffery:ignore - only a build that sets the flag compiles it, so this one cannot tell whether it changes anything
func neverCompiled() {}
#endif

// Each keeps alive on its own what it covers, though either would do with the other in place.
// swiffery:ignore - kept for a caller the store does not see
struct OuterIgnored {
    // swiffery:ignore - kept for a caller the store does not see
    func innerIgnored() {}
}

// Each keeps alive on its own what it covers, which keeps alive what the other covers.
// swiffery:ignore - kept for a caller the store does not see
func ignoredPartner() {
    otherIgnoredPartner()
}

// swiffery:ignore - kept for a caller the store does not see
func otherIgnoredPartner() {
    ignoredPartner()
}

// swiffery:ignore:parameters absent - names a parameter the function lacks // expect: malformed-directive
func lacksTheNamedParameter(value: Int) {} // expect: unused function 'lacksTheNamedParameter(value:)'
