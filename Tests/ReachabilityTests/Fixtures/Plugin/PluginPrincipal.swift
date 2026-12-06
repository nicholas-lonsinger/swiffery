import Foundation
import Library

// Info.plist names it as its bundle's principal class, so the bundle runs it, though only tests import this module.
// No file the scan reads says which bundle that is; were it a test bundle, `--test-module` would say so, as it does for
// Observer.
public final class PluginPrincipal: NSObject {
    override public init() {
        super.init()
        usedByAPluginPrincipal()
    }
}
