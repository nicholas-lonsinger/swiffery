import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// swiffery:ignore - declares a local of an inferred type
func localRouteCount() -> Int {
    let route = makeRoute()
    _ = route
    return 0
}
