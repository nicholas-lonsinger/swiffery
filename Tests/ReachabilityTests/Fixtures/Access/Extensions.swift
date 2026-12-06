public struct Panel {
    public init() {}
}

// Another module calls a member that takes the extension's access.
public extension Panel {
    func show() {}
}

public extension Panel { // expect: redundant-public public extension 'Panel'
    func resize() {}
}

public protocol Stackable {} // expect: redundant-public public protocol 'Stackable'

// A conformance an extension declares is no part of its members' interfaces.
extension Panel: Stackable {
    public func stack() {}
}

extension Panel {
    public func dock() {}

    public func float() {} // expect: redundant-public public instance method 'float()'
}

public struct Distance {} // expect: redundant-public public struct 'Distance'

// What is written public in a type nothing outside the module can name is not, nor is its interface.
struct Drawer {
    public func slide(_: Distance) {} // expect: redundant-public public instance method 'slide(_:)'

    // swiffery:ignore - kept public for when the type is
    public func pull(_: Distance) {}
}

func arrange() {
    Panel().resize()
    Panel().float()
    Drawer().slide(Distance())
    Drawer().pull(Distance())
}
