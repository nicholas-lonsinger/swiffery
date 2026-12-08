import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// An opaque type's underlying type needs no import.
// swiffery:ignore - declares a computed property of an opaque type
struct Opaque {
    var plot: some Any {
        makeRoute()
    }
}
