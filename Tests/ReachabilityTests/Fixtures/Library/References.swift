public struct Counter {
    public init() {}

    public func increment() -> Int {
        step()
    }

    func step() -> Int {
        1
    }

    public func reset() {} // expect: unused instance method 'reset()'
}

public func neverCalled() -> Int { // expect: unused function 'neverCalled()'
    calledOnlyFromUnusedCode() + Counter().increment()
}

func calledOnlyFromUnusedCode() -> Int { // expect: unused function 'calledOnlyFromUnusedCode()'
    2
}
