class Launcher {
    class func main() {
        superclassMainHelper()
    }
}

protocol Startable {}

extension Startable {
    static func main() {} // expect: unused static method 'main()'
}

// The compiler calls its superclass's `main()`, though it conforms to a protocol whose extension provides one.
@main
final class SuperclassMain: Launcher, Startable {}

func superclassMainHelper() {}
