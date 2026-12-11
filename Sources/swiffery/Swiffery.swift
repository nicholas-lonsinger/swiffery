import ArgumentParser
import Foundation
import IndexStoreReader
import Reachability

@main
struct Swiffery: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Find unused Swift code from what an index store and the sources it compiled record.",
        discussion: """
            Exits 0 when the command ran and printed a report that lists nothing, or no report; 1 when it printed one \
            that lists something, in any section; 2 when it could not run.
            """,
        version: Release.version,
        subcommands: [ScanCommand.self, CombineCommand.self])

    static func main() async {
        let status: ExitStatus
        do {
            var command = try parseAsRoot()
            if let subcommand = command as? any Subcommand {
                let outcome = try await subcommand.outcome()
                if case .report(let report) = outcome {
                    print(report, terminator: "")
                }
                status = outcome.status
            } else {
                // ArgumentParser's help subcommand, or this command with no subcommand: both print help.
                try command.run()
                status = .ran
            }
        } catch {
            let message = fullMessage(for: error)
            if exitCode(for: error).isSuccess {
                print(message)
                status = .ran
            } else {
                FileHandle.standardError.write(Data((message + "\n").utf8))
                status = .couldNotRun
            }
        }
        exit(withError: ExitCode(status.rawValue))
    }
}

/// The status `swiffery` exits with.
enum ExitStatus: Int32 {
    /// It ran, and printed a report that lists nothing, or no report.
    case ran = 0
    /// It ran, and printed a report that lists something.
    case listed = 1
    case couldNotRun = 2
}

/// What a subcommand that ran produced.
enum Outcome {
    /// A report to print.
    case report(Report)
    /// A verdict file, written.
    case verdictFile

    var status: ExitStatus {
        switch self {
        case .report(let report): report.findings.isEmpty ? .ran : .listed
        case .verdictFile: .ran
        }
    }
}

/// A subcommand, which `Swiffery.main` runs.
protocol Subcommand: ParsableCommand {
    func outcome() async throws -> Outcome
}

extension Swiffery {
    struct ScanCommand: Subcommand {
        static let configuration = CommandConfiguration(
            commandName: "scan",
            abstract: """
                Print the first-party declarations nothing uses, those only tests or debug-only code use, those code \
                the build did not compile may use, the Swift files it did not compile, the parameters function bodies \
                do not use, the imports of first-party modules files do not need, those it cannot decide as their \
                files hold code whose needs the store does not show, the public and open nothing outside a module \
                needs, the swiffery: directives that change nothing or are wrong, and the resource files and class \
                names in them the scan cannot read.
                """)

        @Option(help: "The index store a build wrote.")
        var indexStore: String

        @Option(
            help: """
                The directory the store's sources, resource files and Swift files it did not compile are under. Its \
                files are first-party, except those under a directory named .build or SourcePackages or ending in \
                .noindex, one holding a cache directory tag, as SwiftPM's scratch directory does, an Xcode \
                derived-data folder, one Xcode's build system created, or another checkout no compiled file is in; \
                findings name them relative to it.
                """)
        var root: String

        @Option(help: "The libIndexStore to read the store with; by default, that of the first swiftc on PATH.")
        var indexStoreLibrary: String?

        @Option(
            name: .customLong("test-module"),
            help: """
                A module to treat as tests, such as a test host app. Repeatable. The report refuses a name that no \
                scan given it found a module of, so with --verdicts a name only another build has is accepted.
                """)
        var testModules: [String] = []

        @Option(
            name: .customLong("exclude"),
            help: """
                A glob of paths to leave out of the report, relative to the root or absolute under it; their code \
                still uses what it references. * matches within a path component, ** across components, ? one \
                character, and a directory covers the files under it. Repeatable.
                """)
        var excludedPaths: [String] = []

        @Option(
            name: .customLong("verdicts"),
            help: """
                A file to write everything the scan judged to, with its verdict, for swiffery combine, in place of \
                printing the report: swiffery combine with this file alone prints it. Not with --exclude, which \
                swiffery combine takes instead.
                """)
        var verdictsPath: String?

        func validate() throws {
            if verdictsPath != nil, !excludedPaths.isEmpty {
                throw ValidationError("--exclude leaves nothing out of a verdict file: give it to swiffery combine")
            }
        }

        func outcome() async throws -> Outcome {
            let library = try indexStoreLibrary.map(IndexStoreLibrary.init(path:)) ?? IndexStoreLibrary()
            let tree = try SourceTree(root: root)
            let excluded = try excludedPaths.map { try Glob($0, in: tree) }
            let contents = try library.readStore(at: indexStore, includingSystemRecords: false)
            let verdicts = try await Verdicts(scanning: contents, tree: tree, testModules: Set(testModules))
            guard let verdictsPath else {
                return .report(try verdicts.report(excluding: excluded))
            }
            try verdicts.write(to: verdictsPath)
            return .verdictFile
        }
    }

    struct CombineCommand: Subcommand {
        static let configuration = CommandConfiguration(
            commandName: "combine",
            abstract: """
                Print the report of several scans of one checkout, each of a build that compiles code the others may \
                not, from the verdict files swiffery scan --verdicts wrote.
                """,
            discussion: """
                A declaration is reported only when a scan that compiled it reports it, no scan shows it used, and no \
                scan's rules keep it for code that scan compiled, with the rules of every scan applied together; a \
                parameter or import only when a scan that compiled it reports it and none that compiled it shows it \
                used or could not judge it. A declaration a scan leaves undecided, and a parameter or import it does \
                not judge only for code it did not compile, waits until a scan has compiled that code. An import is \
                undecided when a scan lists it so, and each other scan that compiled it lists it so, reports it, or \
                would but for code it did not compile. A public or open is reported when a scan judged it and no \
                scan's rules keep it, with the rules of every scan applied together. An ignore directive on \
                declarations or a file is superfluous when, were it the only directive, every scan's verdicts and \
                rules applied together would report the same; one on an import, or a name of an ignore:parameters \
                directive, when with the directives on declarations and files and no other, every scan's verdicts \
                would report the same without it. A Swift file is reported when a scan found it and none compiled \
                it. A file another version of swiffery wrote is refused, and so are files of scans that read one path \
                with different contents, and a --test-module name given to a scan when none of the scans given it \
                found a module of that name.
                """)

        @Option(
            name: .customLong("exclude"),
            help: """
                A glob of paths to leave out of the report, relative to the scans' root. * matches within a path \
                component, ** across components, ? one character, and a directory covers the files under it. \
                Repeatable.
                """)
        var excludedPaths: [String] = []

        @Argument(help: "The verdict files, of scans of one checkout whose roots were the same directory of it.")
        var verdictFiles: [String]

        func outcome() throws -> Outcome {
            let excluded = try excludedPaths.map { pattern in
                guard let glob = Glob(rootRelative: pattern) else {
                    throw ValidationError("--exclude takes a pattern relative to the scans' root: \(pattern)")
                }
                return glob
            }
            return .report(try Report(combining: verdictFiles, excluding: excluded))
        }
    }
}
