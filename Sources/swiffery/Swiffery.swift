import ArgumentParser
import IndexStoreReader
import Reachability

@main
struct Swiffery: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Find unused Swift code from what an index store and the sources it compiled record.",
        subcommands: [ScanCommand.self])
}

extension Swiffery {
    struct ScanCommand: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "scan",
            abstract: """
                Print the first-party declarations nothing uses, those only tests or debug-only code use, those code \
                the build did not compile may use, the parameters function bodies do not use, the imports of \
                first-party modules files do not need, the swiffery: directives that change nothing or are wrong, and \
                the resource files and class names in them the scan cannot read.
                """)

        @Option(help: "The index store a build wrote.")
        var indexStore: String

        @Option(
            help: """
                The directory the store's sources and resource files are under. Its files are first-party, except \
                those under a directory named .build or SourcePackages or ending in .noindex, one Xcode's build \
                system created, or another checkout no compiled file is in; findings name them relative to it.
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
                A glob of paths to leave out of the report, relative to the root or absolute under it; their code \
                still uses what it references. * matches within a path component, ** across components, ? one \
                character, and a directory covers the files under it. Repeatable.
                """)
        var excludedPaths: [String] = []

        func run() async throws {
            let library = try indexStoreLibrary.map(IndexStoreLibrary.init(path:)) ?? IndexStoreLibrary()
            let tree = try SourceTree(root: root)
            let excluded = try excludedPaths.map { try Glob($0, in: tree) }
            let contents = try library.readStore(at: indexStore, includingSystemRecords: false)
            let scan = try await Scan(store: contents, tree: tree, testModules: Set(testModules))
            print(scan.report(excluding: excluded), terminator: "")
        }
    }
}
