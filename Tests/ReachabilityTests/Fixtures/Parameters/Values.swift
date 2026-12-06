// A function passed as a value has the signature the receiving type gives it.
func tick(_ value: Int) {}

func react(code: Int) {}

let handler: (Int) -> Void = react

struct Transform {
    func apply(_ input: Int) -> String {
        "t"
    }

    static func describe(_ input: Int) -> String {
        "d"
    }

    init(seed: Int) {}
}

func passesLocalFunction() -> Int {
    var seen = 0
    func visit(_ element: Int) {
        seen += 1
    }
    [1, 2].forEach(visit)
    return seen
}

// A call through a type written in sugar is no value: the store records it without the call role, with `.init` or
// without.
extension Array where Element == Transform {
    init(count: Int, spare: Int) { // expect: parameter 'spare' of 'init(count:spare:)'
        self.init(repeating: Transform(seed: 0), count: count)
    }

    init(size: Int, unread: Int) { // expect: parameter 'unread' of 'init(size:unread:)'
        self.init(repeating: Transform(seed: 0), count: size)
    }
}
