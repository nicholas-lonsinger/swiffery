import Foundation

// The Objective-C runtime can call a member exposed to it by its selector's name, which fixes its parameters.
final class Widget: NSObject {
    @objc func exposed() {}

    @objc func selected(_ item: Any?) {}

    @objc(renamedWith:) func renamed(_ value: Int) {}

    @IBAction func act(_ sender: Any?) {}

    @IBSegueAction func makeController(_ coder: NSCoder) -> NSObject? {
        nil
    }

    func swiftOnly(_ value: Int) {} // expect: parameter 'value' of 'swiftOnly(_:)'

    func plain() {} // expect: unused instance method 'plain()'
}

@objcMembers
final class Members: NSObject {
    func member(_ value: Int) {}

    // swiffery:ignore:parameters value - for its selector // expect: superfluous-ignore parameter 'value'
    func named(_ value: Int) {}

    @nonobjc func swiftOnly(_ value: Int) {} // expect: parameter 'value' of 'swiftOnly(_:)'
}

final class Generic<Element>: NSObject {
    @objc func exposed(_ value: Int) {}
}

// Objective-C can call these by selector, though no `c:` USR marks them outside a subclass of `NSObject`.
final class Plain {
    @objc func callable() {}

    @IBAction func act(_ sender: Any?) {}

    func notExposed() {} // expect: unused instance method 'notExposed()'
}

@objc extension Plain {
    func extended(_ value: Int) {}
}

@objcMembers
class SwiftMembers {
    func member(_ value: Int) {}
}

final class InheritedMembers: SwiftMembers {
    func inherited(_ value: Int) {}
}

let selection = #selector(Widget.selected(_:))
