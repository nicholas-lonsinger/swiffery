import Atlas // expect: unused-import import of 'Atlas'
import AtlasMaking

// A `public` property of an internal class is as accessible as the class: its type needs no import.
// swiffery:ignore - declares a public property of an inferred type in an internal class
final class Ledger {
    public let route = makeRoute()
}
