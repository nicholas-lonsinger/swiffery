import Atlas
import AtlasMaking

// A member of a `public` extension without a level of its own is `public`.
// swiffery:ignore - the type the extension below extends
public enum Charts {}

// swiffery:ignore - declares a public static property of an inferred type
public extension Charts {
    static let main = makeChart()
}
