import Catalog
import Foundation

// An `@objc` property's USR is Objective-C's, which names no type, and code inlined into other modules can use a
// `public` one.
// swiffery:ignore - exposes a property to Objective-C
public final class Exposed: NSObject {
    @objc public var name = "" // expect: unjudged instance property 'name', whose type the store does not record
}
