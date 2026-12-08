import Atlas // expect: unused-import import of 'Atlas'

// swiffery:ignore - declares a property of a type with an integer generic argument
struct Rack {
    var slots: [2 of Int] = [1, 2]
}
