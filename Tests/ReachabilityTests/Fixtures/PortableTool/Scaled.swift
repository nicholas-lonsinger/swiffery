// Each build compiles one call, and finds the name superfluous only because of the call it does not compile; combined,
// neither call reads the parameter.
// swiffery:ignore:parameters scale - kept for callers to come // expect left: superfluous-ignore parameter 'scale' // expect right: superfluous-ignore parameter 'scale'
func scaled(width: Int, scale: Int) -> Int {
    width
}

func scaledOnEachPlatform() -> Int {
    #if LEFT
    return scaled(width: 1, scale: 2)
    #else
    return scaled(width: 3, scale: 4)
    #endif
}
