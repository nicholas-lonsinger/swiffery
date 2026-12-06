import Foundation
import Library
import Plugin

// LibraryTests.xcconfig names it as the test bundle's principal class.
final class TestPrincipal: NSObject {
    override init() {
        super.init()
        usedOnlyByATestPrincipal()
        _ = PluginPrincipal.self
    }
}
