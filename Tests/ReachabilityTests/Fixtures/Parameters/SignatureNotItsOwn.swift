// A witness's, an override's and an overridden member's signature is not theirs to change.
protocol Handler {
    func handle(event: Int, context: String)
}

struct LoggingHandler: Handler {
    func handle(event: Int, context: String) {
        print(event)
    }
}

// Its conformance is declared apart from it.
struct LateHandler {
    func handle(event: Int, context: String) {
        print(context)
    }
}

extension LateHandler: Handler {}

protocol Greeter {
    func greet(name: String) -> String
}

extension Greeter {
    // A requirement's default implementation.
    func greet(name: String) -> String {
        "hello"
    }

    // No requirement's.
    func wave(times: Int) -> String { // expect: parameter 'times' of 'wave(times:)'
        "wave"
    }
}

struct DefaultGreeter: Greeter {}

struct Point: Hashable {
    let x: Int

    func hash(into hasher: inout Hasher) {}
}

class Shape {
    // Only the initializer the compiler writes for `Square` to inherit it overrides it.
    init(sides: Int) {} // expect: parameter 'sides' of 'init(sides:)'

    func draw(scale: Double) -> String {
        "shape"
    }

    func describe(verbose: Bool) -> String { // expect: parameter 'verbose' of 'describe(verbose:)'
        "shape"
    }
}

final class Square: Shape {
    override func draw(scale: Double) -> String {
        "square"
    }
}

// Code this build does not compile may override it, or declare the conformance it witnesses.
class Renderer {
    func render(scale: Int) -> String {
        "plain"
    }
}

#if NEVER_SET
final class ScaledRenderer: Renderer {
    override func render(scale: Int) -> String {
        "\(scale)"
    }
}
#endif

struct Report {
    func export(format: Int) -> String {
        "report"
    }
}

#if NEVER_SET
protocol Exporting {
    func export(format: Int) -> String
}

extension Report: Exporting {}
#endif

// A class declared in a body overrides it, as a test's fake does.
class Service {
    func fetch(id: Int) -> Int {
        0
    }
}

func fetchFromAFake() -> Int {
    final class Fake: Service {
        override func fetch(id: Int) -> Int {
            id
        }
    }
    let service: Service = Fake()
    return service.fetch(id: 3)
}
