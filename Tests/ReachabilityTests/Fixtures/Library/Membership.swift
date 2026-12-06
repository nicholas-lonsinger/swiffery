// Nothing uses `Tagged`, so the conformance `Counter`'s extension declares is not used either.
public protocol Tagged {} // expect: unused protocol 'Tagged'

extension Counter: Tagged {}

// Nothing in the extension is used, so its constraint keeps nothing alive.
public protocol Constraining {} // expect: unused protocol 'Constraining'

extension Array where Element: Constraining {
    func constrained() {} // expect: unused instance method 'constrained()'
}
