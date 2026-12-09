import Atlas // expect: undecided-import import of 'Atlas'
import AtlasMaking

// The store records nothing of a local struct's property; with `Atlas`, it needs the import.
// swiffery:ignore - declares a property of an inferred type in a local struct
func localRoute() -> Int {
    struct Local {
        let route = makeRoute()
    }
    _ = Local()
    return 0
}
