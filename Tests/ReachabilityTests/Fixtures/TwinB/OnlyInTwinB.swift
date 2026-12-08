func onlyInTwinB() {}

func onlyTwinBCallee(_ unread: Int) { // expect: parameter 'unread' of 'onlyTwinBCallee(_:)'
    onlyTwinBChained()
}

func onlyTwinBChained() {}

func onlyTwinBMaybeCallee() {} // expect: undecided function 'onlyTwinBMaybeCallee()'

func onlyTwinBTestedCallee() {} // expect: tests-or-debug function 'onlyTwinBTestedCallee()'

// It stores a value its declaration writes none for, so it does not compile without an initializer.
class OnlyTwinBStorage {
    let stored: Int

    init(stored: Int) {
        self.stored = stored
    }
}
