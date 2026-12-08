import Atlas
import AtlasMaking

// swiffery:ignore - declares a property of an inferred metatype
struct Legend {
    let kind = type(of: makeRoute())
}
