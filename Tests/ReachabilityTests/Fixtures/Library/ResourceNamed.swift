import Foundation

// Info.plist names it as `Library.NamedWithModule`.
public final class NamedWithModule: NSObject { // expect: redundant-public public class 'NamedWithModule'
    override public init() { // expect: redundant-public public initializer 'init()'
        super.init()
        reachedOnlyFromANamedClass()
    }

    func neverCalled() {} // expect: unused instance method 'neverCalled()'
}

func reachedOnlyFromANamedClass() {}

// Library.xcconfig names it as `$(PRODUCT_MODULE_NAME).NamedWithProductModule`.
public final class NamedWithProductModule: NSObject {} // expect: redundant-public public class 'NamedWithProductModule'

// Info.plist names it without a module, and the runtime finds a Swift class by a bare name only when `@objc` gives it
// that name.
final class NamedWithoutModule: NSObject {} // expect: unused class 'NamedWithoutModule'

// Info.plist names it by its mangled runtime name.
public final class NamedByMangling: NSObject {} // expect: redundant-public public class 'NamedByMangling'

// Info.plist names it as `Library.GenericNamed`, by which the runtime finds no generic class.
public final class GenericNamed<Element>: NSObject {} // expect: unused class 'GenericNamed'

// Info.plist names it as `Library.FilePrivateNamed`, by which the runtime finds no private class: its runtime name
// holds a discriminator.
private final class FilePrivateNamed: NSObject {} // expect: unused class 'FilePrivateNamed'

// Info.plist names it in another module.
final class NamedInAnotherModule: NSObject {} // expect: unused class 'NamedInAnotherModule'

// Library.xcconfig names `Library.Holder.Nested` and its mangled name, and Info.plist `Library.Nested`; the runtime finds
// a nested class only by the mangled name, which the scan does not match.
enum Holder { // expect: unused enum 'Holder'
    final class Nested: NSObject {}
}

// Only a fetched dependency's Info.plist names it, and that file is not first-party.
final class NamedOnlyInAFetchedDependency: NSObject {} // expect: unused class 'NamedOnlyInAFetchedDependency'

// swiffery:ignore - the system instantiates it // expect: superfluous-ignore
final class IgnoredAndNamed: NSObject {}

public func usedOnlyByATestPrincipal() {} // expect: tests-or-debug function 'usedOnlyByATestPrincipal()'

public func usedByAPluginPrincipal() {}

public func usedOnlyByADeclaredTestModulesPrincipal() {} // expect: tests-or-debug function 'usedOnlyByADeclaredTestModulesPrincipal()'
