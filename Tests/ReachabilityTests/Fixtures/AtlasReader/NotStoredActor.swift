import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// swiffery:ignore - declares a property of an inferred type in an actor
actor Navigator {
    let route = makeRoute()
}
