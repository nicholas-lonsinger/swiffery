import Atlas
import AtlasMaking

// The store records nothing of a local struct's property; with `Atlas`, it needs the import.
// swiffery:ignore - declares a property of an inferred type in a local struct
func localRoute() -> Int {
    struct Local {
        let route = makeRoute() // expect: unjudged property 'route' of a local struct, whose type the store does not record
    }
    _ = Local()
    return 0
}
