// Type witnesses the compiler infers, which only the left build's tool names, through the conforming type: the tool
// needs the associated type, the requirement it is inferred from, the witness and each `public` to compile.

// Named as a type, in a function's code.
public protocol Producing { // expect right: unused protocol 'Producing'
    associatedtype Product
    func produce() -> Product
}

public struct Producer: Producing { // expect right: unused struct 'Producer'
    public func produce() -> Int {
        1
    }
}

// Named in an expression, in top-level code.
public protocol Minting { // expect right: unused protocol 'Minting'
    associatedtype Coin
    func mint() -> Coin
}

public struct Mint: Minting { // expect right: unused struct 'Mint'
    public func mint() -> String {
        ""
    }
}

// Named through a subclass the tool declares, of a class whose conformance infers it.
public protocol Labeling { // expect right: unused protocol 'Labeling'
    associatedtype Label
    var label: Label { get }
}

open class Labeled: Labeling { // expect right: unused class 'Labeled'
    public init() {}

    open var label: String {
        ""
    }
}

// Named unqualified, in an extension the tool declares of the conforming type.
public protocol Ranking { // expect right: unused protocol 'Ranking'
    associatedtype Rank
    func rank() -> Rank
}

public struct Ranker: Ranking { // expect right: unused struct 'Ranker'
    public init() {}

    public func rank() -> Int {
        0
    }
}

// The tool names the conforming type's typealias, which fixes the associated type.
public protocol Kinded { // expect right: unused protocol 'Kinded' // expect left: redundant-public public protocol 'Kinded' // expect combined: redundant-public public protocol 'Kinded'
    associatedtype Kind // expect left: unused associated type 'Kind' // expect combined: unused associated type 'Kind'
    func kind() -> Kind // expect left: unused instance method 'kind()' // expect combined: unused instance method 'kind()'
}

public struct Explicit: Kinded { // expect right: unused struct 'Explicit'
    public typealias Kind = Int

    public func kind() -> Int { // expect left: unused instance method 'kind()' // expect combined: unused instance method 'kind()'
        0
    }
}

// An associated type of the name the tool names, of a protocol no type the tool names it on conforms to.
protocol Unrelated { // expect: unused protocol 'Unrelated'
    associatedtype Product
}
