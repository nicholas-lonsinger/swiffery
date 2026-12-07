// Conformances only a build with `DEBUG` declares, whose associated type the compiler infers from a witness, of types
// shipped code uses, while shipped code uses the associated type: what they need to compile is used only by debug-only
// code.
protocol Detailing {
    associatedtype Detail
    func detail() -> Detail // expect debug: tests-or-debug instance method 'detail()' // expect release: undecided instance method 'detail()'
}

struct Shown: Detailing {
    typealias Detail = Int

    func detail() -> Int { // expect debug: tests-or-debug instance method 'detail()' // expect release: undecided instance method 'detail()'
        0
    }
}

struct Inspected {}

#if DEBUG
extension Inspected: Detailing {
    func detail() -> Int {
        1
    }
}
#endif

// The witness is a superclass's member.
class Described {
    func detail() -> Int { // expect debug: tests-or-debug instance method 'detail()' // expect release: unused instance method 'detail()'
        2
    }
}

final class Probed: Described {}

#if DEBUG
extension Probed: Detailing {}
#endif

func detailType<D: Detailing>(_ value: D) -> Any.Type {
    _ = value
    return D.Detail.self
}

func debugConformances() {
    _ = detailType(Shown())
    _ = (Inspected(), Probed())
}
