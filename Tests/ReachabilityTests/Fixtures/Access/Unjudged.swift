// Lowering any of these would fail, or the store does not show what needs it.

@frozen
public struct Frozen {
    public init() {} // expect: redundant-public public initializer 'init()'
}

@_spi(Access) public func spiOnly() {}

// A public extension's type must be public, and its member takes the extension's level.
public struct Shelf {}

public extension Shelf {
    @_spi(Access) func spied() {}
}

@nonexhaustive
public enum Growing {
    case first
}

@_fixed_layout
public struct FixedLayout {}

public struct Deployed { // Its member must be public throughout.
    public init() {} // expect: redundant-public public initializer 'init()'

    @available(macOS 10.15, *)
    @backDeployed(before: macOS 99)
    public func latest() -> Int {
        1
    }
}

@available(macOS 10.15, *)
@_originallyDefinedIn(module: "Former", macOS 99)
public func moved() -> Int {
    2
}

public internal(set) var counter = 0

@_cdecl("access_exported")
public func exportedToC() {}

@inlinable
public func inlined() -> Int { // expect: redundant-public public function 'inlined()'
    inlinedHelper()
}

// An inlinable body calls it.
public func inlinedHelper() -> Int {
    1
}

public struct ABIType {} // In a `@usableFromInline` declaration's interface.

@usableFromInline
func abiVisible(_ value: ABIType) {
    _ = value
}

// Code another module does not compile in this build names it.
public func onlyFreeBSD() {} // expect: undecided function 'onlyFreeBSD()'

// swiffery:ignore - kept public for code this repository does not hold
public func keptPublic() {}

package struct PackagedType {}

// A package declaration's interface is as accessible as `package`.
public struct InPackageInterface {}

package func packaged(_ value: InPackageInterface) -> PackagedType {
    _ = value
    return PackagedType()
}

package struct PackageBox {
    package init() {}

    // Another module of the package calls it.
    public func open() {}
}

func useUnjudged() {
    _ = Frozen()
    spiOnly()
    Shelf().spied()
    _ = (Growing.first, FixedLayout())
    if #available(macOS 10.15, *) {
        _ = Deployed().latest() + moved()
    }
    counter += 1
    exportedToC()
    _ = inlined()
    abiVisible(ABIType())
    keptPublic()
    _ = packaged(InPackageInterface())
}
