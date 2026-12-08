import Portable

_ = takes(1, unread: 2)
usedOnBothAndIgnored()
overriddenMembers()
inferredAssociatedTypes()
typesWithAttributeMembers()
print(storedValues())
print(platformName(), helped(), scaledOnEachPlatform())

// Top-level code calls it in a local declaration's initial value.
func calledInALocalDeclaration() -> Int {
    1
}

do {
    let local = calledInALocalDeclaration()
    print(local)
}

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

// The left build compiles the code that names it, which only calls it.
func render(title: String, scale: Int) -> String { // expect left: parameter 'scale' of 'render(title:scale:)' // expect combined: parameter 'scale' of 'render(title:scale:)'
    title
}

print(render(title: "a", scale: 1))
#if LEFT
print(render(title: "b", scale: 2))
useLeftLibrary()
#endif

// No build compiles the code that names it.
func draw(width: Int) -> Int {
    0
}

print(draw(width: 1))
#if NEITHER
print(draw(width: 2))
#endif
