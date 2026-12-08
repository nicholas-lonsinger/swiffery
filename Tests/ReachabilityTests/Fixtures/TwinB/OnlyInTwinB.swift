func onlyInTwinB() {}

func onlyTwinBCallee(_ unread: Int) { // expect: parameter 'unread' of 'onlyTwinBCallee(_:)'
    onlyTwinBChained()
}

func onlyTwinBChained() {}

func onlyTwinBMaybeCallee() {} // expect: undecided function 'onlyTwinBMaybeCallee()'

func onlyTwinBTestedCallee() {} // expect: tests-or-debug function 'onlyTwinBTestedCallee()'
