// Only tests depend on it in the left build, so it is test code there; a program depends on it in the right build.

public func aid() {} // expect left: unused function 'aid()'

public func helper() {} // expect right: unused function 'helper()' // expect combined: tests-or-debug function 'helper()'
