import Catalog

// swiffery:ignore - a subclass `Override.swift` subclasses in turn
class OakShelf: Shelf {}

// swiffery:ignore - calls the method `Override.swift` overrides
func arrange(_ shelf: Shelf) {
    shelf.arrange()
}
