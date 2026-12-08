import Foundation

// Members an attribute of a type the program keeps requires the type to have, which nothing calls: the type does not
// compile without them, whether code reads a dynamic member, calls a value or applies a builder or not.

// Nothing reads a dynamic member.
@dynamicMemberLookup
struct LookupMarker {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }
}

// The attribute requires the protocol to have one, which its extension gives; the conformer's own it does not need.
@dynamicMemberLookup
protocol LookupThroughProtocol {}

extension LookupThroughProtocol {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }
}

struct LookupRecord: LookupThroughProtocol {
    subscript(dynamicMember member: String) -> Int { // expect: unused subscript 'subscript(dynamicMember:)'
        member.count + 1
    }
}

// An enumeration's, in an extension of it.
@dynamicMemberLookup
enum LookupChoice {
    case only
}

extension LookupChoice {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }
}

// An actor's.
@dynamicMemberLookup
actor LookupActor {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }
}

// A superclass's, and a protocol extension's, which carry no attribute.
class LookupBase {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }
}

@dynamicMemberLookup
final class LookupDerived: LookupBase {}

protocol LookupPlain {}

extension LookupPlain {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }
}

@dynamicMemberLookup
struct LookupThroughPlain: LookupPlain {}

// Either form satisfies the attribute. A subscript that takes a further parameter is no dynamic member subscript.
@dynamicMemberLookup
struct LookupForms {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }

    subscript(dynamicMember keyPath: KeyPath<LookupMarker, Int>) -> Int {
        0
    }

    subscript(dynamicMember member: String, scale: Int) -> Int { // expect: unused subscript 'subscript(dynamicMember:_:)'
        member.count * scale
    }
}

// Calling a value calls a superclass's method the store records no call of; a type nothing calls takes its method from
// a protocol extension.
class CallableBase {
    func dynamicallyCall(withArguments arguments: [Int]) -> Int {
        arguments.count
    }
}

@dynamicCallable
final class CallableDerived: CallableBase {}

protocol CallablePlain {}

extension CallablePlain {
    func dynamicallyCall(withKeywordArguments arguments: KeyValuePairs<String, Int>) -> Int {
        arguments.count
    }
}

@dynamicCallable
struct CallableThroughPlain: CallablePlain {}

// Extensions of types outside the analyzed code, whose members attributed types take through other such types: the
// store records neither that `Hashable` refines `Equatable` nor that `NSKeyedArchiver`'s superclass is `NSCoder`.
extension Equatable {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }

    func dynamicallyCall(withArguments arguments: [Int]) -> Int {
        arguments.count
    }
}

@dynamicMemberLookup
struct LookupThroughHashable: Hashable {}

@dynamicCallable
struct CallableThroughHashable: Hashable {}

extension NSCoder {
    subscript(dynamicMember member: String) -> Int {
        member.count
    }
}

@dynamicMemberLookup
final class LookupThroughArchiver: NSKeyedArchiver {}

// A builder nothing applies.
@resultBuilder
enum UnappliedBuilder {
    static func buildBlock(_ parts: Int...) -> Int {
        parts.count
    }

    static func buildExpression(_ part: Int) -> Int { // expect: unused static method 'buildExpression(_:)'
        part
    }
}

// A wrapper nothing applies; and one whose initializer that takes no argument gives a wrapped property written without
// an initial value its first value, where the store records a call of `init(wrappedValue:)`.
@propertyWrapper
struct UnappliedWrapper {
    var wrappedValue: Int {
        1
    }
}

@propertyWrapper
struct DefaultedWrapper {
    var wrappedValue: Int

    init() {
        wrappedValue = 0
    }

    init(wrappedValue: Int) {
        self.wrappedValue = wrappedValue
    }

    init(start: Int) { // expect: unused initializer 'init(start:)'
        wrappedValue = start
    }
}

struct DefaultedHolder {
    @DefaultedWrapper var count: Int
}

// A global actor requires `shared`, which witnesses `GlobalActor`'s requirement.
@globalActor
actor PortableStage {
    static let shared = PortableStage()
}

@PortableStage
final class StagedCounter {}

func typesWithAttributeMembers() {
    print(LookupMarker(), LookupRecord(), LookupChoice.only, LookupActor(), LookupDerived(), LookupThroughPlain())
    print(LookupForms(), CallableDerived()(1, 2), CallableThroughPlain(), UnappliedBuilder.self, UnappliedWrapper.self)
    print(DefaultedHolder().count, StagedCounter.self)
    print(LookupThroughHashable(), CallableThroughHashable(), LookupThroughArchiver.self)
}
