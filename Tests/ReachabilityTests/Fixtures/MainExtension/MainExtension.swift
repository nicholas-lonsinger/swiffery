struct ExtensionMain {}

// The mark is on an extension, and the compiler calls the `main()` of the type it extends.
@main
extension ExtensionMain {
    static func main() {
        extensionMainHelper()
    }
}

func extensionMainHelper() {}
