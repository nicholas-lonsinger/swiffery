// A body that only stops the program is a stub's.
func notYetWritten(input: Int) -> Int {
    fatalError("not written yet")
}

func notWrittenEither(input: Int) -> Int {
    Swift.preconditionFailure()
}

func stop() -> Never {
    fatalError()
}

// A function that never returns and is not the standard library's way to stop the program can do real work.
func usage(name: String) { // expect: parameter 'name' of 'usage(name:)'
    stop()
}
