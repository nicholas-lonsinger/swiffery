import Exported
import Portable

usedOnTheLeft()
_ = UsedOnTheLeftType()
ignoredAndUsedOnTheLeft()
let taken = takes
_ = taken(3, 4)
_ = Head.self
_ = RightConformer.self
_ = IgnoredConformer.self

func unusedInLeftTool() {} // expect left: unused function 'unusedInLeftTool()' // expect combined: unused function 'unusedInLeftTool()'

// swiffery: nonsense // expect left: malformed-directive // expect combined: malformed-directive
