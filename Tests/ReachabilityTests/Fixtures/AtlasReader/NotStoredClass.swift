import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// A class's property's type needs no import.
// swiffery:ignore - declares a property of an inferred type in a class
final class Keeper {
    private let route = makeRoute()
}
