// The other modules name none of these: each is in the interface of a declaration they do.

public struct Token { // A parameter's type and a result's.
    public static func + (lhs: Token, rhs: Token) -> Token {
        lhs
    }
}

public func make() -> Token {
    Token()
}

public func defaultTimes() -> Int { // A default argument's callee.
    1
}

public func spend(_ token: Token, times: Int = defaultTimes()) {
    _ = (token, times)
}

public struct Failure: Error {} // A thrown error's type.

public func risky() throws(Failure) {}

public protocol Pickable {} // A generic parameter's constraint.

public struct Pick: Pickable {}

public func makePick() -> Pick {
    Pick()
}

public func pick<T: Pickable>(_ item: T) -> T {
    item
}

public struct Aliased {} // A typealias's underlying type.

public typealias Alias = Aliased

public func makeAlias() -> Alias {
    Aliased()
}

public struct Carried {} // An enumeration case's associated value.

public enum Message {
    case carry(Carried)
}

public func makeMessage() -> Message {
    .carry(Carried())
}

public struct Served {} // A protocol requirement's result.

public protocol Service {
    func serve() -> Served
}

struct Waiter: Service {
    func serve() -> Served {
        Served()
    }
}

public func anyService() -> any Service {
    Waiter()
}

public protocol Root {} // A refined protocol.

public protocol Refined: Root {}

open class Base { // An exported class's superclass.
    public init() {}
}

public final class Derived: Base {}

@propertyWrapper
public struct Clamped { // A wrapped property's wrapper type, with the members it requires to be as accessible.
    public var wrappedValue: Int

    public init(wrappedValue: Int) {
        self.wrappedValue = wrappedValue
    }
}

public struct Settings {
    @Clamped public var level = 1

    public init() {}
}

public final class Store { // The type of a property whose type is not written.
    public init() {}
}

public enum Registry {
    public static let shared = Store()
}

public struct Preferences { // The type of a variable whose type is not written, through what its value calls.
    public init() {} // expect: redundant-public public initializer 'init()'
}

func makePreferences() -> Preferences {
    Preferences()
}

public let preferences = makePreferences()

public struct Theme {} // The same, through a variable whose type is not written either.

func makeTheme() -> Theme {
    Theme()
}

let defaultTheme = makeTheme()

public let theme = defaultTheme

public struct Summary {} // The same, through a declaration local to the value.

func makeSummary() -> Summary {
    Summary()
}

public let summary = {
    let made = makeSummary()
    return made
}()

public protocol Packable {} // The constraint of an extension an exported member is in.

public struct Box<Item> {
    public init() {}
}

public struct Packed: Packable {}

extension Box where Item: Packable {
    public func pack() {}
}

public protocol Conformed {} // expect: redundant-public public protocol 'Conformed'

// Conforming to a protocol puts it in no interface.
public struct Conformer: Conformed {
    public init() {}
}

public protocol Shape {}

public struct Underlying: Shape {} // expect: redundant-public public struct 'Underlying'

// An opaque result's underlying type is not part of the interface.
public func makeShape() -> some Shape {
    Underlying()
}

// A global actor is not part of the interface of a function it isolates.
@globalActor
public actor Stage { // expect: redundant-public public actor 'Stage'
    public static let shared = Stage() // expect: redundant-public public static property 'shared'
}

@Stage
public func staged() {}

// A type's global actor is.
@globalActor
public actor Pool {
    public static let shared = Pool()
}

@Pool
public final class Pooled {
    public init() {}
}
