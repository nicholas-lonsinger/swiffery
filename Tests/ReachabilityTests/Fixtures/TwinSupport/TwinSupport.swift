// Only the tests' copy of `Twin.swift` calls it, from a function whose TwinA copy the tool calls.
public func calledOnlyByTwinTests() {} // expect: tests-or-debug function 'calledOnlyByTwinTests()'
