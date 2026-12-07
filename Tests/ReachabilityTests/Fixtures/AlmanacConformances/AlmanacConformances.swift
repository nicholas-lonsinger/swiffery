import AlmanacExtras

// A conformance whose member the compiler synthesizes in this module: `hashValue`, for an explicit `hash(into:)`.
extension Lens: @retroactive Equatable, @retroactive Hashable {
    public static func == (lhs: Lens, rhs: Lens) -> Bool {
        true
    }

    public func hash(into hasher: inout Hasher) {}
}
