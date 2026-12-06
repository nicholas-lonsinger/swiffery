import Foundation

final class Widget: NSObject {
    // The Objective-C runtime can call it by its selector's name.
    @objc func exposed() {}

    // Naming it in `#selector` fixes none of its parameters: the selector changes with them.
    @objc func selected(_ item: Any?) {} // expect: parameter 'item' of 'selected(_:)'

    func plain() {} // expect: unused instance method 'plain()'
}

// Objective-C can call these by selector, though no `c:` USR marks them outside a subclass of `NSObject`.
final class Plain {
    @objc func callable() {}

    @IBAction func act(_ sender: Any?) {} // expect: parameter 'sender' of 'act(_:)'

    func notExposed() {} // expect: unused instance method 'notExposed()'
}

let selection = #selector(Widget.selected(_:))
