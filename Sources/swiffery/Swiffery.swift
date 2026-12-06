import ArgumentParser
import IndexStoreReader
import Reachability

@main
struct Swiffery: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Find unused Swift code from what an index store records.",
        subcommands: [ScanCommand.self])
}

extension Swiffery {
    struct ScanCommand: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "scan",
            abstract: "Print the first-party declarations nothing uses, then those only tests reach.")

        @Option(help: "The index store a build wrote.")
        var indexStore: String

        @Option(
            help: """
                The directory the store's sources are under. Its files are first-party, except those under a \
                directory named .build or SourcePackages or ending in .noindex; findings name them relative to it.
                """)
        var root: String

        @Option(help: "The libIndexStore to read the store with; by default, that of the first swiftc on PATH.")
        var indexStoreLibrary: String?

        @Option(
            name: .customLong("test-module"),
            help: "A module to treat as tests, such as a test host app. Repeatable.")
        var testModules: [String] = []

        @Option(
            name: .customLong("exclude"),
            help: """
                A glob of root-relative paths to leave out of the report; their code still uses what it references. \
                * matches within a path component, ** across components, ? one character. Repeatable.
                """)
        var excludedPaths: [String] = []

        func run() throws {
            let library = try indexStoreLibrary.map(IndexStoreLibrary.init(path:)) ?? IndexStoreLibrary()
            let tree = try SourceTree(root: root)
            let contents = try library.readStore(at: indexStore, includingSystemRecords: false)
            let scan = try Scan(store: contents, tree: tree, testModules: Set(testModules))
            print(scan.report(excluding: excludedPaths.map(Glob.init)), terminator: "")
        }
    }
}
