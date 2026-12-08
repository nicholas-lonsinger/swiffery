import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// swiffery:ignore - declares a static property of an inferred type in a struct
struct Defaults {
    static let route = makeRoute()
}
