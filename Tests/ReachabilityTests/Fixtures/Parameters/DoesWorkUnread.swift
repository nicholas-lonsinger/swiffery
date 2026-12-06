actor Counter {}

// Each of these parameters does work without a read.
func tally(in counter: isolated Counter) -> Int {
    1
}

func onCaller(isolation: isolated (any Actor)? = #isolation) async -> Int {
    2
}

struct Ticket: ~Copyable {
    deinit {
        print("redeemed")
    }
}

// The ticket's lifetime ends in the call, which runs its deinitializer there.
func redeem(_ ticket: consuming Ticket) {}

// A caller chooses `Value` through the one parameter whose type names it.
func typeName<Value>(of sample: Value) -> String {
    "\(Value.self)"
}

func size<Value>(of type: Value.Type) -> Int {
    MemoryLayout<Value>.size
}

// A call on the type chooses its type's generic parameters, and those of the types around it, through a metatype.
struct Registry<Element> {
    init(of type: Element.Type) {}

    // Another parameter names `Element`.
    init(_ first: Element, as type: Element.Type) {} // expect: parameter 'first' of 'init(_:as:)' // expect: parameter 'type' of 'init(_:as:)'

    static func capacity(for type: Element.Type) -> Int {
        0
    }

    struct Entry {
        static func make(_ type: Element.Type) -> Int {
            1
        }
    }

    // A value of the type has chosen it already.
    func count(of type: Element.Type) -> Int { // expect: parameter 'type' of 'count(of:)'
        2
    }
}

extension Registry {
    init(for type: Element.Type, reserving capacity: Int) { // expect: parameter 'capacity' of 'init(for:reserving:)'
        self.init(of: Element.self)
    }
}

// None of these does: another part of the signature names `Value`, or it is no generic parameter of the function.
func zero<Value: Numeric>(of type: Value.Type) -> Value { // expect: parameter 'type' of 'zero(of:)'
    .zero
}

func echo<Value>(_ seed: Value, as type: Value.Type) -> Value { // expect: parameter 'type' of 'echo(_:as:)'
    seed
}

func outer<T>(_ value: T) -> Int {
    func local(_ type: T.Type) -> Int { // expect: parameter 'type' of 'local(_:)'
        2
    }
    return local(T.self)
}

func inspect(_ ticket: borrowing Ticket) {} // expect: parameter 'ticket' of 'inspect(_:)'

func touch(_ value: inout Int) {} // expect: parameter 'value' of 'touch(_:)'

func width(of type: Int.Type) -> Int { // expect: parameter 'type' of 'width(of:)'
    8
}
