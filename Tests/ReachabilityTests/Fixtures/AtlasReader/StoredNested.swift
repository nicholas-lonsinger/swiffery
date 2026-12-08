import Atlas
import AtlasMaking

// swiffery:ignore - declares a property of an inferred type in a struct nested in a class
final class Archive {
    struct Entry {
        let route = makeRoute()
    }
}
