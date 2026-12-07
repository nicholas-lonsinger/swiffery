// Compiled into both TwinA and TwinB: the tool uses TwinA's copy of `twinUsed()` and neither copy of `twinUnused()`.
public func twinUsed() -> Int {
    1
}

public func twinUnused() {} // expect: unused function 'twinUnused()'

// The tool calls TwinA's copy. Only the ignore keeps TwinB's alive, and with it what only TwinB's build has.
// swiffery:ignore - TwinB's copy is called by name at run time
public func twinIgnored() {
    #if TWIN_B
    onlyInTwinB()
    #endif
}

// The parameters module calls TwinA's copy; the parameter is reported once.
public func twinTakes(_ value: Int) -> Int { // expect: parameter 'value' of 'twinTakes(_:)'
    1
}

// The tool calls TwinA's copy, and only TwinB's copy calls what only TwinB has: TwinA's copy alive keeps nothing for
// TwinB's code.
public func twinCaller() {
    #if TWIN_B
    onlyTwinBCallee()
    #endif
}
