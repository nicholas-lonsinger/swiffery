public func coreUsedByCommand() -> Int {
    1
}

// The command depends on this module and runs as a program, so what only its tests reach here is listed.
public func commandCoreOnlyTested() -> Int { // expect: test-only function 'commandCoreOnlyTested()'
    2
}
