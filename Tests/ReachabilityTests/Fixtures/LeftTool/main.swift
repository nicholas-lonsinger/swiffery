import Portable

usedOnTheLeft()
_ = UsedOnTheLeftType()
ignoredAndUsedOnTheLeft()
let taken = takes
_ = taken(3, 4)

func unusedInLeftTool() {} // expect left: unused function 'unusedInLeftTool()' // expect combined: unused function 'unusedInLeftTool()'

// swiffery: nonsense // expect left: malformed-directive // expect combined: malformed-directive
