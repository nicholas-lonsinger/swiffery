import Foundation

final class Widget: NSObject {
    // The Objective-C runtime can call it by its selector's name.
    @objc func exposed() {}

    func plain() {} // expect: unused instance method 'plain()'
}
