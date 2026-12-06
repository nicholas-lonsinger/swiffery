// A parameter written `_` is unused by declaration.
func ignoresTheSecond(_ first: Int, _: Int) -> Int {
    first
}

func labelsTheSecond(first: Int, second _: Int) -> Int {
    first
}
