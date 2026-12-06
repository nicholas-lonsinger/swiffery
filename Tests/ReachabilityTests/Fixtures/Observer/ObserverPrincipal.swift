import Foundation
import Library

// A test bundle's Info.plist names it as its principal class. The scan is told this module is tests, so it is a test
// root; Plugin is the same shape untold.
public final class ObserverPrincipal: NSObject {
    override public init() {
        super.init()
        usedOnlyByADeclaredTestModulesPrincipal()
    }
}
