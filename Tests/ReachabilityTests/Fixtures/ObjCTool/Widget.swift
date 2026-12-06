import Foundation

final class Widget: NSObject {
    // The Objective-C runtime can call it by its selector's name.
    @objc func exposed() {}

    func plain() {} // expect: unused instance method 'plain()'
}

// Objective-C can call these by selector, though no `c:` USR marks them outside a subclass of `NSObject`.
final class Plain {
    @objc func callable() {}

    @IBAction func act(_ sender: Any?) {}

    func notExposed() {} // expect: unused instance method 'notExposed()'
}
