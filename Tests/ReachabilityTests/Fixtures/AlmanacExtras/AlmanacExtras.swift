import Almanac

// Conformances whose members the compiler synthesizes in this module: `hashValue`, for an explicit `hash(into:)`.
extension Mark: @retroactive Hashable {
    public static func == (lhs: Mark, rhs: Mark) -> Bool {
        true
    }

    public func hash(into hasher: inout Hasher) {}
}

extension ManagedBuffer: @retroactive Hashable {
    public static func == (lhs: ManagedBuffer, rhs: ManagedBuffer) -> Bool {
        lhs === rhs
    }

    public func hash(into hasher: inout Hasher) {}
}

open class Folio: Archive {}
