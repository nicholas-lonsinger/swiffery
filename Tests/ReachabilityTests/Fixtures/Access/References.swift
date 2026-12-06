// Another module names it through a plain import.
public struct Shown {
    public init() {}
}

// Only modules that import this one with `@testable` name it.
public struct TestedOnly { // expect: tests-or-debug struct 'TestedOnly' // expect: redundant-public public struct 'TestedOnly'
    public init() {} // expect: redundant-public public initializer 'init()'
}

public func usedInside() -> Int { // expect: redundant-public public function 'usedInside()'
    1
}

// Another module calls the initializer the compiler writes for it, through its own name.
public enum Mode: Int {
    case on = 1
    case off
}

public func neverUsed() {} // expect: unused function 'neverUsed()'

// Only a `@testable` importer names it, in a public declaration's interface.
public struct Supported {} // expect: tests-or-debug struct 'Supported'

// A compilation of another module names it through a `@testable` import, and another through a plain one.
public struct BothWays {
    public init() {}
}

// Another module binds it through the declaration its macro writes beside it, `$current`, which takes its level.
public enum Context {
    @TaskLocal public static var current = 0
}

// Another module calls it; it reaches what only this module uses.
public func exercise() {
    _ = usedInside() + Context.current
    _ = quiet()
    arrange()
    useUnjudged()
    useCompilerCalled()
    _ = (makeNode(), stamped(), scopedOnly())
}

// Only a module that imports it alone with `@testable` names it.
public func scopedOnly() -> Int { // expect: redundant-public public function 'scopedOnly()'
    2
}
