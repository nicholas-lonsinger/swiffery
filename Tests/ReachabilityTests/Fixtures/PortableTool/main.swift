import Portable

_ = takes(1, unread: 2)
usedOnBothAndIgnored()

#if RIGHT
calledOnTheRight()
do {
    let namedOnTheRight = 1
    let testedOnTheLeft = 2
    print(namedOnTheRight + testedOnTheLeft)
}
#endif

#if NEITHER
namedByNeither()
#endif

#if DEBUG && NEITHER
testedOnTheLeftNamedInDebugCode()
#endif
