import Catalog

// The store shows the use of `Catalog` only as the relation of the override to the method it overrides.
// swiffery:ignore - overrides a method of `Catalog`'s class through a subclass of this module
final class TallShelf: OakShelf {
    override func arrange() {}
}
