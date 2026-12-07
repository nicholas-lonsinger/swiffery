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

public typealias Seasonal = Season

/// Forwards the member names it does not declare to the value it wraps, and wraps what they name.
@dynamicMemberLookup
public struct Lens<Wrapped> {
    let wrapped: Wrapped

    public init(_ wrapped: Wrapped) {
        self.wrapped = wrapped
    }

    public subscript<Value>(dynamicMember path: KeyPath<Wrapped, Value>) -> Lens<Value> {
        Lens<Value>(wrapped[keyPath: path])
    }
}
