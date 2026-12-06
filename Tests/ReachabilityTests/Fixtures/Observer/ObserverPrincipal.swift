import Foundation
import Library

// A test bundle's Info.plist names it as its principal class. The scan is told this module is tests, so it is a test
// root; Plugin is the same shape untold.
public final class ObserverPrincipal: NSObject { // expect: redundant-public public class 'ObserverPrincipal'
    override public init() { // expect: redundant-public public initializer 'init()'
        super.init()
        usedOnlyByADeclaredTestModulesPrincipal()
    }
}
