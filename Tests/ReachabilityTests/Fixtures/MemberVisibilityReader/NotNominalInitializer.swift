import Almanac
import Catalog

// swiffery:ignore - reads a member the compiler synthesizes on the result of an initializer, whose type is not written
func springName() -> String? {
    Season(rawValue: "spring")?.rawValue // expect: unjudged member 'rawValue' of a value whose type is not written, until the type is written
}
