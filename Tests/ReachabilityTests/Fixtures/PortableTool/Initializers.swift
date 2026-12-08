// A class or an actor that stores a value its declaration writes no initial value for does not compile without a
// designated initializer, whether code calls one or not. Code reads each property here, and constructs no type.

class StoredBase {
    let base: Int

    init() {
        base = 1
    }

    func value() -> Int {
        base
    }
}

final class StoredVariable {
    var count: Int

    init(count: Int) {
        self.count = count
    }
}

final class StoredOptionalConstant {
    let count: Int?

    init() {
        count = nil
    }
}

final class StoredSpelledOptional {
    var count: Optional<Int>

    init() {
        count = nil
    }
}

final class StoredObserved {
    var count: Int {
        didSet {}
    }

    init() {
        count = 0
    }
}

final class StoredPair {
    let (first, second): (Int, Int)

    init() {
        (first, second) = (1, 2)
    }
}

final class StoredUnowned {
    unowned let owner: StoredBase

    init(owner: StoredBase) {
        self.owner = owner
    }
}

@propertyWrapper
struct PlainWrapper<Value> {
    var wrappedValue: Value
}

final class StoredWrapped {
    @PlainWrapper var count: Int

    init() {
        count = 1
    }
}

actor StoredActor {
    let count: Int

    init() {
        count = 1
    }
}

// A subclass needs its own for the property it adds.
class StoredParent {
    let parent: Int

    init(parent: Int) {
        self.parent = parent
    }
}

final class StoredChild: StoredParent {
    let child: Int

    init(child: Int) {
        self.child = child
        super.init(parent: child)
    }
}

// Each build keeps the first it writes; any other is still listed, as a convenience initializer is.
final class StoredPerBuild {
    let count: Int

    #if LEFT
    init(left: Int) {
        count = left
    }
    #else
    init(right: Int) {
        count = right
    }
    #endif

    init(either: Int) { // expect: unused initializer 'init(either:)'
        count = either
    }

    convenience init() { // expect: unused initializer 'init()'
        self.init(either: 0)
    }
}

// One overriding or witnessing a declaration outside the analyzed code lives with the type: the first written is
// still listed.
final class StoredLiteral: ExpressibleByIntegerLiteral {
    let count: Int

    init(count: Int) { // expect: unused initializer 'init(count:)'
        self.count = count
    }

    init(integerLiteral value: Int) {
        count = value
    }
}

// The compiler writes `init(from:)` for a `Decodable` class only where the class takes none: not where it writes a
// convenience one, in its declaration or in an extension, or a protocol extension gives one.
final class StoredDecodedConvenience: Decodable {
    let count: Int

    init(count: Int) {
        self.count = count
    }

    convenience init(from decoder: any Decoder) throws {
        fatalError("decoded by no one")
    }
}

final class StoredDecodedInExtension {
    let count: Int

    init(count: Int) {
        self.count = count
    }
}

extension StoredDecodedInExtension: Decodable {
    convenience init(from decoder: any Decoder) throws {
        fatalError("decoded by no one")
    }
}

struct StoredUndecodable {}

protocol StoredDecodedModel: Decodable {}

extension StoredDecodedModel {
    init(from decoder: any Decoder) throws {
        fatalError("decoded by no one")
    }
}

final class StoredDecodedByProtocol: StoredDecodedModel {
    let part: StoredUndecodable

    init(part: StoredUndecodable) {
        self.part = part
    }
}

// What a wrapper gives a property written without a value is the wrapper's to say: this one gives it none, though the
// property is optional and other code constructs the wrapper, and an initializer in an extension never gives one.
@propertyWrapper
struct StartedWrapper {
    var wrappedValue: Int?

    init(start: Int) {
        wrappedValue = start
    }
}

final class StoredWrappedOptional {
    @StartedWrapper var count: Int?

    init() {
        _count = StartedWrapper(start: 1)
    }
}

@propertyWrapper
struct GenericWrapper<Value> {
    var wrappedValue: Value
}

extension GenericWrapper where Value: ExpressibleByNilLiteral {
    init() { // expect: unused initializer 'init()'
        self.init(wrappedValue: nil)
    }
}

final class StoredGenericWrapped {
    @GenericWrapper var count: Int

    init(count: Int) {
        self.count = count
    }
}

// Each property starts with a value, so the class's initializer is still listed; and a structure, which has its
// memberwise initializer once its own are deleted.
final class StoredWithValues {
    var count = 0
    var label: String?
    var mark: Int!
    var parenthesized: (Int)?
    lazy var doubled = count * 2
    weak var owner: StoredBase?
    var computed: Int {
        count
    }

    init() {} // expect: unused initializer 'init()'

    func total() -> Int {
        count + (label?.count ?? 0) + mark + (parenthesized ?? 0) + doubled + (owner?.value() ?? 0) + computed
    }
}

struct StoredValue {
    let count: Int

    init(other: Int) { // expect: unused initializer 'init(other:)'
        count = other
    }
}

func storedValues() -> [Int?] {
    [
        (nil as StoredBase?)?.value(), (nil as StoredVariable?)?.count, (nil as StoredOptionalConstant?)?.count,
        (nil as StoredSpelledOptional?)?.count, (nil as StoredObserved?)?.count, (nil as StoredPair?)?.second,
        (nil as StoredUnowned?)?.owner.value(), (nil as StoredWrapped?)?.count, (nil as StoredActor?)?.count,
        (nil as StoredChild?)?.child, (nil as StoredPerBuild?)?.count, (nil as StoredLiteral?)?.count,
        (nil as StoredDecodedConvenience?)?.count, (nil as StoredDecodedInExtension?)?.count,
        (nil as StoredDecodedByProtocol?)?.part == nil ? 0 : 1, (nil as StoredWrappedOptional?)?.count ?? 0,
        StartedWrapper(start: 0).wrappedValue, (nil as StoredGenericWrapped?)?.count,
        (nil as StoredWithValues?)?.total(), (nil as StoredValue?)?.count,
    ]
}
