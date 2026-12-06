// A capability: its type admits the caller, and nothing reads its value.
struct Capability {}

func privileged(_ capability: Capability) -> Int { // expect: parameter 'capability' of 'privileged(_:)'
    1
}

// A subscript's parameters are a function's.
struct Grid {
    subscript(row: Int, column: Int) -> Int { // expect: parameter 'column' of 'subscript(_:_:)'
        row
    }
}

// A closure's, an enumeration case's, a requirement's and an accessor's parameters are never findings.
enum Event {
    case moved(x: Int, y: Int)
}

protocol Sink {
    func accept(value: Int)
}

struct Gauge {
    var level: Int {
        get { 0 }
        set(ignored) {}
    }
}

func adding() -> Int {
    let add: (Int, Int) -> Int = { a, b in a }
    return add(1, 2)
}

struct Printer: Sink {
    func accept(value: Int) {
        // A local function's signature is its own, whatever the declaration it is written in witnesses.
        func format(_ number: Int, width: Int) -> String { // expect: parameter 'width' of 'format(_:width:)'
            "\(number)"
        }
        print(format(value, width: 4))
    }
}

// Nothing records what a local type's member witnesses, so its parameters are not judged.
func withLocalType() {
    struct Local: Sink {
        func accept(value: Int) {}
    }
    let sinks: [any Sink] = [Local(), Printer()]
    for sink in sinks {
        sink.accept(value: 1)
    }
}
