import Foundation
import Library

// Info.plist names it as its bundle's principal class, so the bundle runs it, though only tests import this module.
public final class PluginPrincipal: NSObject {
    override public init() {
        super.init()
        usedByAPluginPrincipal()
    }
}
