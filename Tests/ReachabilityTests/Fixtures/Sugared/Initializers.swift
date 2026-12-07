struct Plain {
    // `Plain?(seed:)` calls `Optional`'s initializer of these labels, never this one.
    init(seed: Int) { // expect: unused initializer 'init(seed:)'
        print(seed)
    }
}

protocol Seeded {
    init(seeded: Int)
}

extension Seeded {
    init(viaProtocol: Int) {
        self.init(seeded: viaProtocol)
    }
}

extension Optional: Seeded {
    init(seeded: Int) {
        self = seeded > 0 ? nil : nil
    }
}

extension Optional where Wrapped == Plain {
    init(seed: Int) {
        self = seed > 0 ? nil : nil
    }

    init(parenthesized: Int) {
        self = parenthesized > 0 ? nil : nil
    }

    init(fromUnusedCode: Int) { // expect: unused initializer 'init(fromUnusedCode:)'
        self = fromUnusedCode > 0 ? nil : nil
    }

    init(inLocalFunction: Int) {
        self = inLocalFunction > 0 ? nil : nil
    }

    init(nobody: Int) { // expect: unused initializer 'init(nobody:)'
        self = nobody > 0 ? nil : nil
    }
}

extension Optional {
    init(count: Int, spare: Int = 0) {
        self = count + spare > 0 ? nil : nil
    }

    init(count: Int, required: Int) { // expect: unused initializer 'init(count:required:)'
        self = count + required > 0 ? nil : nil
    }

    init(times: Int, then body: () -> Void) {
        body()
        self = times > 0 ? nil : nil
    }

    init(all values: Int...) {
        self = values.isEmpty ? nil : nil
    }

    init(generic: Int) {
        self = generic > 0 ? nil : nil
    }

    init<each Value>(packing values: repeat each Value) {
        for value in repeat each values {
            print(value)
        }
        self = nil
    }

    init(wrapping value: Wrapped) {
        self = value
    }

    // A call of an optional closure is no initializer's.
    init(_ text: String) { // expect: unused initializer 'init(_:)'
        self = text.isEmpty ? nil : nil
    }
}

extension Array {
    init(parenthesized: Int) {
        self = parenthesized > 0 ? [] : []
    }

    init(pair: Int) {
        self = pair > 0 ? [] : []
    }

    // The store records which of two initializers of one label `[Plain](pair: 1)` calls.
    init(pair: String) { // expect: unused initializer 'init(pair:)'
        self = pair.isEmpty ? [] : []
    }
}

extension Dictionary {
    init(parenthesized: Int) {
        self = parenthesized > 0 ? [:] : [:]
    }
}

// The standard library conforms `Optional`, `Array` and `Dictionary` to these protocols.
extension ExpressibleByNilLiteral {
    init(nothingBut seed: Int) {
        self = nil
        print(seed)
    }
}

extension RangeReplaceableCollection {
    init(reserving capacity: Int) {
        self.init()
        reserveCapacity(capacity)
    }
}

extension ExpressibleByDictionaryLiteral {
    init(emptyAfter seed: Int) {
        self = [:]
        print(seed)
    }
}

struct Maker<T> {
    func make() -> T? {
        T?(generic: 1)
    }
}

// The store attributes what a local function's body names to the declaration around it.
func callsFromALocalFunction() {
    func local() {
        _ = Plain?(inLocalFunction: 1)
    }
    local()
}

func unused() { // expect: unused function 'unused()'
    _ = Plain?(fromUnusedCode: 1)
}

struct Notifier {
    let handler: ((String) -> Void)?

    func notify() {
        handler?("text")
    }
}
