import Foundation

// Info.plist names it as `Library.NamedWithModule`.
public final class NamedWithModule: NSObject {
    override public init() {
        super.init()
        reachedOnlyFromANamedClass()
    }

    func neverCalled() {} // expect: unused instance method 'neverCalled()'
}

func reachedOnlyFromANamedClass() {}

// Library.xcconfig names it as `$(PRODUCT_MODULE_NAME).NamedWithProductModule`.
public final class NamedWithProductModule: NSObject {}

// Info.plist names it without a module, and the runtime finds a Swift class by a bare name only when `@objc` gives it
// that name.
final class NamedWithoutModule: NSObject {} // expect: unused class 'NamedWithoutModule'

// Info.plist names it in another module.
final class NamedInAnotherModule: NSObject {} // expect: unused class 'NamedInAnotherModule'

// Library.xcconfig names `Library.Holder.Nested` and Info.plist `Library.Nested`, by neither of which the runtime finds
// a nested class.
enum Holder { // expect: unused enum 'Holder'
    final class Nested: NSObject {}
}

// Only a fetched dependency's Info.plist names it, and that file is not first-party.
final class NamedOnlyInAFetchedDependency: NSObject {} // expect: unused class 'NamedOnlyInAFetchedDependency'

// swiffery:ignore - the system instantiates it // expect: superfluous-ignore
final class IgnoredAndNamed: NSObject {}

public func usedOnlyByATestPrincipal() {} // expect: tests-or-debug function 'usedOnlyByATestPrincipal()'

public func usedByAPluginPrincipal() {}
