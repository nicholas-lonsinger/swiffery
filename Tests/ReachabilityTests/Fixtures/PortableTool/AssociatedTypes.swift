// Requirements nothing calls, with their witnesses, that a conformance needs to compile while the program uses an
// associated type the compiler infers from the witnesses.

// The program names the associated type generically.
protocol Producer {
    associatedtype Product
    func produce() -> Product
}

struct Factory: Producer {
    func produce() -> Int {
        1
    }
}

func describe<P: Producer>(_ producer: P, _ product: P.Product) -> String {
    "\(producer) \(product)"
}

// The program names the type the compiler infers through the conforming type.
protocol Source {
    associatedtype Item
    subscript(index: Int) -> Item { get }
}

struct Counter: Source {
    subscript(index: Int) -> Int {
        index
    }
}

// A protocol extension's member is the witness the compiler infers from, for a nested type.
protocol Measuring {
    associatedtype Unit
    func unit() -> Unit
}

extension Measuring {
    func unit() -> Double {
        0
    }
}

enum Measures {
    struct Ruler: Measuring {}
}

// A superclass's member is the witness the compiler infers from, and a subclass names the type through the
// superclass's conformance.
protocol Labeling {
    associatedtype Label
    var label: Label { get }
}

class Labeled {
    var label: String {
        ""
    }
}

class Badge: Labeled, Labeling {}

final class Sticker: Badge {}

// The requirement names another associated type, whose constraint fixes the one the program uses.
protocol Batching {
    associatedtype Element
    associatedtype Batch: Sequence where Batch.Element == Element
    func batch() -> Batch
}

struct Batcher: Batching {
    func batch() -> [Int] {
        []
    }
}

// The requirement names the associated type through a typealias.
protocol Pairing {
    associatedtype Half
    typealias Pair = (Half, Half)
    func pair() -> Pair
}

struct Pairer: Pairing {
    func pair() -> (Int, Int) {
        (0, 0)
    }
}

// The protocol's default for the associated type is not what the witness infers.
protocol Defaulting {
    associatedtype Value = Int
    func value() -> Value
}

struct Texts: Defaulting {
    func value() -> String {
        ""
    }
}

// The program names an associated type the protocol's default fixes, through the conforming type.
protocol Tagging {
    associatedtype Tag = Int
}

struct Tagged: Tagging {}

// A typealias in the conforming type fixes the associated type.
protocol Fixing {
    associatedtype Fixed
    func fixed() -> Fixed // expect: unused instance method 'fixed()'
}

struct Fixer: Fixing {
    typealias Fixed = Int

    func fixed() -> Int { // expect: unused instance method 'fixed()'
        1
    }
}

func fixedValue<F: Fixing>(_ fixer: F, _ fixed: F.Fixed) -> String {
    "\(fixer) \(fixed)"
}

// A nested type of an extension of the conforming type fixes the associated type.
protocol Nesting {
    associatedtype Nested
    func nested() -> Nested // expect: unused instance method 'nested()'
}

struct Nester: Nesting {}

extension Nester {
    struct Nested {}

    func nested() -> Nested { // expect: unused instance method 'nested()'
        Nested()
    }
}

func nestedValue<N: Nesting>(_ nester: N, _ nested: N.Nested) -> String {
    "\(nester) \(nested)"
}

// Nothing uses the associated type.
protocol Spare {
    associatedtype Part // expect: unused associated type 'Part'
    func part() -> Part // expect: unused instance method 'part()'
}

struct Spares: Spare {
    func part() -> Int { // expect: unused instance method 'part()'
        1
    }
}

func inferredAssociatedTypes() {
    _ = describe(Factory(), 3)
    let item: Counter.Item = 0
    let unit: Measures.Ruler.Unit = 0
    let label: Sticker.Label = ""
    let element: Batcher.Element = 0
    let half: Pairer.Half = 0
    let value: Texts.Value = ""
    let tag: Tagged.Tag = 0
    _ = (Counter(), item, unit, label, element, half, value, tag)
    _ = (fixedValue(Fixer(), 1), nestedValue(Nester(), Nester.Nested()), Spares())
}
