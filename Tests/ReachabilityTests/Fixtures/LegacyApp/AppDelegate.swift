import AppKit

@NSApplicationMain
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {}

    func unusedHelper() {} // expect: unused instance method 'unusedHelper()'
}
