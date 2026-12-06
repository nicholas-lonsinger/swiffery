import CommandCore

// The compiler calls the `main()` of the type marked `@main`, here one an extension of its protocol provides.
@main
struct Command: Runnable {
    static let subcommands: [any Subcommand.Type] = [Scan.self]

    struct Scan: Subcommand {
        func run() -> Int {
            coreUsedByCommand()
        }
    }
}

protocol Runnable {
    static var subcommands: [any Subcommand.Type] { get }
}

extension Runnable {
    static func main() {
        for subcommand in subcommands {
            print(subcommand.init().run())
        }
    }
}

protocol Subcommand {
    init()
    func run() -> Int
}

func commandOnlyTested() -> Int { // expect: tests-or-debug function 'commandOnlyTested()'
    1
}
