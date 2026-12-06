public final class Session {
    public init() {}

    deinit {
        Session.closeAll()
    }

    static func closeAll() {}

    public var name: String {
        get {
            "session"
        }
        set {
            record(newValue)
        }
    }

    func record(_ name: String) {} // expect: parameter 'name' of 'record(_:)'
}
