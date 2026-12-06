// The compiler calls the type's own `main()`, not the one an extension of a protocol it conforms to provides.
@main
struct OwnMain: Launchable {
    static func main() {
        ownMainHelper()
    }
}

protocol Launchable {}

extension Launchable {
    static func main() {} // expect: unused static method 'main()'
}

func ownMainHelper() {}
