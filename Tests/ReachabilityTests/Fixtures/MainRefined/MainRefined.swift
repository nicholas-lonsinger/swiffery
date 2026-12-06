protocol Started {}

extension Started {
    static func main() {} // expect: unused static method 'main()'
}

protocol StartedAgain: Started {}

extension StartedAgain {
    static func main() {
        refinedMainHelper()
    }
}

class StartedBase: StartedAgain {}

// The compiler calls the `main()` of the most refined protocol its superclass conforms to.
@main
final class RefinedMain: StartedBase {}

func refinedMainHelper() {}
