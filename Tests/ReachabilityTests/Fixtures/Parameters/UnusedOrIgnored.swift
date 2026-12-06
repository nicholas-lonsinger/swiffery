// The function is its own finding.
func neverCalled(value: Int) {} // expect: unused function 'neverCalled(value:)'

func neverCalledEither() { // expect: unused function 'neverCalledEither()'
    func helper(value: Int) {}
    helper(value: 1)
}

// swiffery:ignore - kept for a caller the store does not see
func ignoredAndUnused(value: Int) {}

// The directive hides the parameter, so it is not superfluous.
// swiffery:ignore - kept whole for a later caller
func ignoredButUsed(value: Int) {}

// A local function nothing calls has its parameters judged no more than an unused function does: nothing calls it
// when only it, or only another such function, does.
func withLocalFunctions() -> Int {
    func called(_ value: Int, scale: Int) -> Int { // expect: parameter 'scale' of 'called(_:scale:)'
        value
    }
    func neverCalled(value: Int) {}
    func callsOnlyItself(depth: Int, extra: Int) -> Int {
        callsOnlyItself(depth: depth - 1, extra: 0)
    }
    func calledOnlyByTheUncalled(value: Int) {}
    func uncalled() {
        calledOnlyByTheUncalled(value: 1)
    }
    return called(1, scale: 2)
}
