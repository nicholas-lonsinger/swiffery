// Compiled into both TwinA and TwinB: the tool uses TwinA's copy of `twinUsed()` and neither copy of `twinUnused()`.
public func twinUsed() -> Int {
    1
}

public func twinUnused() {} // expect: unused function 'twinUnused()'
