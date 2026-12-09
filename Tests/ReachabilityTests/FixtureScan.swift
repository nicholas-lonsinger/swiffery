import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability
import ResourceReferences
import SourceFacts

/// The modules in `Fixtures`, compiled by `swiftc` into an index store for each build, and the scan of each store.
///
/// The fixtures are copied to a temporary directory, which is the scans' root, so that a file can be compiled and then
/// deleted, as an incremental build leaves its unit behind.
struct FixtureScan: Sendable {
    @TaskLocal static var current: FixtureScan?

    /// A build the fixtures compile in, into a store of its own.
    enum Build: String, Sendable, CaseIterable {
        /// With `-D DEBUG`, as the stores the scan reads usually are: every module but the two platforms' compiles in
        /// it.
        case debug
        /// Without `DEBUG`: the modules whose findings depend on it compile in it too.
        case release
        /// With `-D DEBUG -D LEFT`, as one platform's debug build: the modules whose scans are combined with the right
        /// build's compile in it.
        case left
        /// With `-D DEBUG -D RIGHT`, as another platform's.
        case right
        /// With `-D DEBUG`, as `debug`: the modules that compile a file more than once, into several modules or twice
        /// into one, apart, so that deleting what its own report lists unused recompiles only them.
        case twins

        /// The compilation flags every module of the build sets.
        var flags: [String] {
            switch self {
            case .debug, .twins: ["DEBUG"]
            case .release: []
            case .left: ["DEBUG", "LEFT"]
            case .right: ["DEBUG", "RIGHT"]
            }
        }
    }

    /// A fixture module: the directories of `Fixtures` that hold its sources, and how it compiles.
    struct Module: Sendable {
        enum Role {
            case library
            /// A program whose entry point is a file's top-level code.
            case executable
            /// A program whose entry point is a type marked `@main`.
            case mainType
            case tests
        }

        /// How a module compiles besides its compilation flags.
        enum Setting {
            /// For `@testable import`.
            case testable
            /// With the `MemberImportVisibility` upcoming feature.
            case memberImportVisibility
            /// In the Swift 6 language mode.
            case swift6
            /// With the Clang module of its own name whose module map is in its directory.
            case mixedLanguage
            /// Finding the Clang modules whose module maps are in this directory of `Fixtures`.
            case clangModules(in: String)
            /// With this header of `Fixtures` as its bridging header.
            case bridgingHeader(String)
            /// Built with library evolution.
            case libraryEvolution
            /// With `-module-alias`, as `Name=RealName`.
            case moduleAlias(String)
            /// Declaring `overlay` the module a file that imports it and `bystander` loads too.
            case crossImportOverlay(bystander: String, overlay: String)
            /// In the package of this name, whose modules see each other's `package` declarations.
            case package(String)
        }

        let name: String
        let directories: [String]
        let role: Role
        /// The compilation flags it sets besides its build's.
        let flags: [String]
        let settings: [Setting]
        let builds: Set<Build>
        /// The directory its objects are written to, which tells its compilation from another of the same module.
        let objectsDirectory: String

        /// - Parameter configuration: What tells this compilation of the module from another the build also runs.
        init(
            name: String, directory: String, role: Role, alsoCompiling otherDirectories: [String] = [],
            flags: [String] = [], settings: [Setting] = [], builds: Set<Build> = [.debug],
            configuration: String? = nil
        ) {
            self.name = name
            directories = [directory] + otherDirectories
            self.role = role
            self.flags = flags
            self.settings = settings
            self.builds = builds
            objectsDirectory = configuration.map { "\(name)-\($0)" } ?? name
        }

        /// The arguments its settings pass `swiftc`, for fixtures copied to `root`.
        func arguments(root: URL) -> [String] {
            settings.flatMap { setting -> [String] in
                switch setting {
                case .testable: ["-enable-testing"]
                case .memberImportVisibility: ["-enable-upcoming-feature", "MemberImportVisibility"]
                case .swift6: ["-swift-version", "6"]
                case .mixedLanguage:
                    ["-import-underlying-module", "-I", root.appendingPathComponent(directories[0]).fileSystemPath]
                case .clangModules(let directory): ["-I", root.appendingPathComponent(directory).fileSystemPath]
                case .bridgingHeader(let header):
                    ["-import-objc-header", root.appendingPathComponent(header).fileSystemPath]
                case .libraryEvolution: ["-enable-library-evolution"]
                case .moduleAlias(let alias): ["-module-alias", alias]
                case .crossImportOverlay: []
                case .package(let name): ["-package-name", name]
                }
            }
        }
    }

    /// In the order they compile.
    static let modules: [Module] = {
        var modules = [
            Module(name: "Dependency", directory: "SourcePackages/checkouts/Dependency", role: .library),
            Module(name: "Library", directory: "Library", role: .library, alsoCompiling: ["DerivedSources.noindex"]),
            Module(name: "TestSupport", directory: "TestSupport", role: .library),
            Module(name: "Tool", directory: "Tool", role: .executable),
            Module(name: "TestHost", directory: "TestHost", role: .executable),
            Module(name: "Plugin", directory: "Plugin", role: .library),
            Module(name: "Observer", directory: "Observer", role: .library),
            Module(name: "LibraryTests", directory: "LibraryTests", role: .tests),
            Module(name: "ProgramCore", directory: "ProgramCore", role: .library),
            Module(name: "Program", directory: "Program", role: .executable),
            Module(name: "ProgramTests", directory: "ProgramTests", role: .tests),
            Module(name: "CommandCore", directory: "CommandCore", role: .library),
            Module(name: "Command", directory: "Command", role: .mainType),
            Module(name: "CommandTests", directory: "CommandTests", role: .tests),
            Module(name: "MainOwn", directory: "MainOwn", role: .mainType),
            Module(name: "MainExtension", directory: "MainExtension", role: .mainType),
            Module(name: "MainSuperclass", directory: "MainSuperclass", role: .mainType),
            Module(name: "MainRefined", directory: "MainRefined", role: .mainType),
            Module(name: "Script", directory: "Script", role: .executable),
            Module(name: "Conditional", directory: "Conditional", role: .executable, builds: [.debug, .release]),
            Module(
                name: "ConditionalTests", directory: "ConditionalTests", role: .tests, builds: [.debug, .release]),
            Module(name: "Parameters", directory: "Parameters", role: .executable),
            Module(name: "Sugared", directory: "Sugared", role: .executable),
            Module(name: "Catalog", directory: "Catalog", role: .library, settings: [.testable]),
            Module(name: "CatalogOperators", directory: "CatalogOperators", role: .library),
            Module(name: "CatalogNesting", directory: "CatalogNesting", role: .library),
            Module(name: "CatalogExtras", directory: "CatalogExtras", role: .library, settings: [.testable]),
            Module(name: "CatalogConformances", directory: "CatalogConformances", role: .library),
            Module(name: "CatalogExports", directory: "CatalogExports", role: .library),
            Module(name: "CatalogFoundation", directory: "CatalogFoundation", role: .library),
            Module(name: "Almanac", directory: "Almanac", role: .library),
            Module(name: "AlmanacExtras", directory: "AlmanacExtras", role: .library),
            Module(name: "AlmanacConformances", directory: "AlmanacConformances", role: .library),
            Module(name: "Atlas", directory: "Atlas", role: .library),
            Module(name: "AtlasNaming", directory: "AtlasNaming", role: .library),
            Module(name: "AtlasMaking", directory: "AtlasMaking", role: .library),
            Module(name: "AtlasReader", directory: "AtlasReader", role: .library),
            Module(name: "LedgerProtocols", directory: "LedgerProtocols", role: .library),
            Module(name: "Ledger", directory: "Ledger", role: .library),
            Module(name: "LedgerConformances", directory: "LedgerConformances", role: .library),
            Module(name: "LedgerIndexing", directory: "LedgerIndexing", role: .library),
            Module(
                name: "LedgerOutliers", directory: "LedgerOutliers", role: .library,
                settings: [.clangModules(in: "LedgerC")]),
            Module(
                name: "LedgerMaking", directory: "LedgerMaking", role: .library,
                settings: [.clangModules(in: "LedgerC")]),
            Module(
                name: "LedgerReader", directory: "LedgerReader", role: .library,
                settings: [.clangModules(in: "LedgerC")]),
            Module(name: "Reader", directory: "Reader", role: .library),
            Module(name: "ConformanceReader", directory: "ConformanceReader", role: .library),
            Module(name: "MemberReader", directory: "MemberReader", role: .library),
            Module(
                name: "MemberVisibilityReader", directory: "MemberVisibilityReader", role: .library,
                settings: [.memberImportVisibility]),
            Module(name: "ConcurrencyReader", directory: "ConcurrencyReader", role: .library, settings: [.swift6]),
            Module(
                name: "EntryReader", directory: "EntryReader", role: .mainType, settings: [.memberImportVisibility]),
            Module(name: "Mixed", directory: "Mixed", role: .library, settings: [.mixedLanguage]),
            Module(
                name: "MixedReader", directory: "MixedReader", role: .library, settings: [.clangModules(in: "Mixed")]),
            Module(
                name: "Configured", directory: "Configured", role: .library, flags: ["CONFIGURED_A"],
                configuration: "A"),
            Module(name: "Configured", directory: "Configured", role: .library, configuration: "B"),
            Module(name: "Outside", directory: "SourcePackages/checkouts/Outside", role: .library),
            Module(
                name: "TupleConfigured", directory: "TupleConfigured", role: .library, flags: ["TUPLE_CONFIGURED_A"],
                settings: [.memberImportVisibility], configuration: "A"),
            Module(
                name: "TupleConfigured", directory: "TupleConfigured", role: .library,
                settings: [.memberImportVisibility], configuration: "B"),
            Module(name: "SharedA", directory: "Shared", role: .library, flags: ["SHARED_A"]),
            Module(name: "SharedB", directory: "SharedB", role: .library, alsoCompiling: ["Shared"]),
            Module(name: "Resilient", directory: "Resilient", role: .library, settings: [.libraryEvolution]),
            Module(name: "ResilientReader", directory: "ResilientReader", role: .library),
            Module(name: "Partner", directory: "Partner", role: .library),
            Module(
                name: "AliasReader", directory: "AliasReader", role: .library,
                settings: [.moduleAlias("Reader=Partner")]),
            Module(name: "Portable", directory: "Portable", role: .library, builds: [.left, .right]),
            Module(
                name: "Exported", directory: "Exported", role: .library, alsoCompiling: ["ExportedLeft"],
                builds: [.left]),
            Module(
                name: "Exported", directory: "Exported", role: .library, alsoCompiling: ["ExportedRight"],
                builds: [.right]),
            Module(name: "ExportedClient", directory: "ExportedClient", role: .executable, builds: [.left, .right]),
            Module(
                name: "Crossing", directory: "Crossing", role: .library, alsoCompiling: ["CrossingLeft"],
                builds: [.left]),
            Module(
                name: "Crossing", directory: "Crossing", role: .library, alsoCompiling: ["CrossingRight"],
                builds: [.right]),
            Module(name: "LeftLibrary", directory: "LeftLibrary", role: .library, builds: [.left]),
            Module(name: "PortableTool", directory: "PortableTool", role: .executable, builds: [.left, .right]),
            Module(name: "LeftTool", directory: "LeftTool", role: .executable, builds: [.left]),
            Module(name: "TestingAid", directory: "TestingAid", role: .library, builds: [.left, .right]),
            Module(name: "RightTool", directory: "RightTool", role: .executable, builds: [.right]),
            Module(name: "PortableTests", directory: "PortableTests", role: .tests, builds: [.left]),
            Module(name: "Access", directory: "Access", role: .library, settings: [.testable, .package("access")]),
            Module(name: "AccessSupport", directory: "AccessSupport", role: .library),
            Module(name: "AccessClient", directory: "AccessClient", role: .executable, settings: [.package("access")]),
            Module(name: "AccessTests", directory: "AccessTests", role: .tests),
            Module(
                name: "AccessTwice", directory: "AccessTwice", role: .executable, flags: ["TESTING"],
                configuration: "Testing"),
            Module(name: "AccessTwice", directory: "AccessTwice", role: .executable, configuration: "Plain"),
            Module(name: "TwinSupport", directory: "TwinSupport", role: .library, builds: [.twins]),
            Module(name: "TwinA", directory: "Twin", role: .library, builds: [.twins]),
            Module(
                name: "TwinB", directory: "Twin", role: .library, alsoCompiling: ["TwinB"], flags: ["TWIN_B"],
                builds: [.twins]),
            Module(
                name: "TwinTests", directory: "TwinTests", role: .tests, alsoCompiling: ["Twin"],
                flags: ["TWIN_TESTS"], builds: [.twins]),
            Module(name: "TwinTool", directory: "TwinTool", role: .executable, builds: [.twins]),
            Module(
                name: "Twice", directory: "Twice", role: .library, flags: ["TWICE_A"], builds: [.twins],
                configuration: "A"),
            Module(name: "Twice", directory: "Twice", role: .library, builds: [.twins], configuration: "B"),
        ]
        modules += [
            Module(name: "LiteralTypes", directory: "LiteralTypes", role: .executable, builds: [.left, .right]),
            Module(name: "LiteralDefaults", directory: "LiteralDefaults", role: .library, builds: [.left, .right]),
            Module(name: "LiteralStage", directory: "LiteralStage", role: .library, builds: [.left, .right]),
            Module(name: "LiteralClient", directory: "LiteralClient", role: .executable, builds: [.left, .right]),
        ]
        #if canImport(ObjectiveC)
        modules.append(Module(name: "ObjCTool", directory: "ObjCTool", role: .executable))
        modules.append(Module(name: "LegacyApp", directory: "LegacyApp", role: .mainType))
        modules.append(
            Module(
                name: "Bridged", directory: "Bridged", role: .library, settings: [.bridgingHeader("Bridged/Bridge.h")]))
        modules.append(Module(name: "BridgedReader", directory: "BridgedReader", role: .library))
        #endif
        #if canImport(Darwin)
        // A cross-import overlay named as Apple names its own, which the store records under its declaring module's
        // name.
        modules.append(
            Module(
                name: "Pair", directory: "Pair", role: .library,
                settings: [.crossImportOverlay(bystander: "Partner", overlay: "_Pair_Partner")]))
        modules.append(Module(name: "_Pair_Partner", directory: "_Pair_Partner", role: .library))
        modules.append(Module(name: "OverlayReader", directory: "OverlayReader", role: .library))
        modules.append(Module(name: "OverlayListedReader", directory: "OverlayListedReader", role: .library))
        modules.append(
            Module(
                name: "OverlayDirectReader", directory: "OverlayDirectReader", role: .library,
                settings: [.memberImportVisibility]))
        modules.append(Module(name: "OverlayClient", directory: "OverlayClient", role: .library))
        modules.append(Module(name: "Watching", directory: "Watching", role: .library))
        modules.append(Module(name: "WatchedModels", directory: "WatchedModels", role: .library))
        modules.append(Module(name: "WatchedClient", directory: "WatchedClient", role: .executable))
        #endif
        #if canImport(Distributed)
        modules.append(Module(name: "CatalogActors", directory: "CatalogActors", role: .library))
        modules.append(Module(name: "CatalogStage", directory: "CatalogStage", role: .library))
        modules.append(
            Module(
                name: "ActorReader", directory: "ActorReader", role: .library, settings: [.memberImportVisibility]))
        modules.append(Module(name: "ActorTool", directory: "ActorTool", role: .executable, builds: [.left, .right]))
        modules.append(
            Module(name: "ActorScopes", directory: "ActorScopes", role: .executable, builds: [.left, .right]))
        modules.append(
            Module(name: "ActorSystemAlias", directory: "ActorSystemAlias", role: .library, builds: [.left, .right]))
        modules.append(Module(name: "ActorStage", directory: "ActorStage", role: .library, builds: [.left, .right]))
        modules.append(
            Module(name: "ActorClient", directory: "ActorClient", role: .executable, builds: [.left, .right]))
        #endif
        #if canImport(AppIntents)
        modules.append(Module(name: "Intents", directory: "Intents", role: .library))
        #endif
        return modules
    }()

    /// The modules the scan is told are tests.
    static let namedTestModules: Set<String> = ["TestHost", "Observer"]

    /// The fixture sources each build compiles, relative to `Fixtures`.
    static func sourcePaths(_ build: Build) -> [String] {
        let modules = modules.filter { $0.builds.contains(build) }
        return Set(modules.flatMap { $0.directories.flatMap { sources(in: fixtures, $0) } }).sorted()
    }

    /// The files in `Fixtures` in a format `ResourceFormat` reads, relative to `Fixtures`, which every scan reads.
    static let resourcePaths = files.filter {
        ResourceFormat(fileName: URL(fileURLWithPath: $0).lastPathComponent) != nil
    }

    /// The Swift files in `Fixtures`, relative to `Fixtures`.
    static let swiftPaths = files.filter { $0.hasSuffix(".swift") }

    /// Every file in `Fixtures`, relative to `Fixtures`, sorted.
    private static let files: [String] = {
        func files(in directory: String) -> [String] {
            let directoryURL = directory.isEmpty ? fixtures : fixtures.appendingPathComponent(directory)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directoryURL.fileSystemPath)) ?? []
            return names.flatMap { name in
                let path = directory.isEmpty ? name : "\(directory)/\(name)"
                var isDirectory: ObjCBool = false
                _ = FileManager.default.fileExists(
                    atPath: fixtures.appendingPathComponent(path).fileSystemPath, isDirectory: &isDirectory)
                return isDirectory.boolValue ? files(in: path) : [path]
            }
        }
        return files(in: "").sorted()
    }()

    /// A Library source the build writes, compiles and deletes.
    static let deletedSource = "Library/Deleted.swift"

    static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")

    /// Where the fixtures were copied: the scans' root.
    let root: String
    /// What each build's store holds.
    let contents: [Build: IndexStoreContents]
    let scans: [Build: Verdicts]
    /// What each build's scan finds.
    let findings: [Build: [Finding]]
    /// What the left and the right builds' scans find combined, or why they cannot be.
    let combinedFindings: Result<[Finding], ContentMismatch>
    /// The warnings `swiftc` gave each build the scans read.
    let warnings: [Build: [Warning]]

    /// A warning `swiftc` gives, where it is relative to the directory the compilation wrote to, and what it says.
    struct Warning: Hashable, Comparable, CustomStringConvertible {
        let path: String
        /// `nil` for a warning about no place in a file.
        let position: Position?
        let message: String

        var description: String {
            "\(path):\(position.map { "\($0.line):\($0.column)" } ?? "-"): \(message)"
        }

        static func < (lhs: Warning, rhs: Warning) -> Bool {
            lhs.description < rhs.description
        }
    }

    /// The scan of the debug build's store.
    var scan: Verdicts {
        scans[.debug]!
    }

    static func build(in directory: URL) async throws -> FixtureScan {
        let root = directory.appendingPathComponent("sources")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixtures, to: root)
        let deleted = root.appendingPathComponent(deletedSource)
        try "public typealias Deleted = NamedOnlyByADeletedFile\n".write(to: deleted, atomically: true, encoding: .utf8)
        let warnings = try compile(sourcesAt: root, in: directory, indexing: true)
        try FileManager.default.removeItem(at: deleted)

        let tree = try SourceTree(root: root.fileSystemPath)
        var contents: [Build: IndexStoreContents] = [:]
        var scans: [Build: Verdicts] = [:]
        for build in Build.allCases {
            let store = directory.appendingPathComponent(build.rawValue).appendingPathComponent("store")
            contents[build] = try IndexStoreLibrary().readStore(at: store.fileSystemPath, includingSystemRecords: false)
            let testModules = namedTestModules.filter { name in
                modules.contains { $0.name == name && $0.builds.contains(build) }
            }
            scans[build] = try await Verdicts(scanning: contents[build]!, tree: tree, testModules: testModules)
        }
        return FixtureScan(
            root: root.fileSystemPath, contents: contents, scans: scans, findings: scans.mapValues { $0.findings() },
            combinedFindings: Result { () throws(ContentMismatch) in
                try scans[.left]!.combined(with: scans[.right]!).findings()
            }, warnings: warnings)
    }

    /// Compiles the modules of each of `builds` from a copy of the fixtures at `root`, into a directory of `directory`
    /// named for the build, with an index store there if `indexing`, and returns the warnings `swiftc` gives each
    /// build, sorted.
    static func compile(
        sourcesAt root: URL, in directory: URL, indexing: Bool, builds: [Build] = Build.allCases
    ) throws -> [Build: [Warning]] {
        var warnings: [Build: [Warning]] = [:]
        let compiler = try Toolchain.swiftcOnPath()
        let testingArguments = try Self.testingArguments()
        for build in builds {
            warnings[build] = []
            let output = directory.appendingPathComponent(build.rawValue)
            let modulesDirectory = output.appendingPathComponent("modules")
            try FileManager.default.createDirectory(at: modulesDirectory, withIntermediateDirectories: true)
            for module in modules where module.builds.contains(build) {
                let objects = output.appendingPathComponent("objects").appendingPathComponent(module.objectsDirectory)
                try FileManager.default.createDirectory(at: objects, withIntermediateDirectories: true)
                var arguments = ["-module-name", module.name, "-I", modulesDirectory.fileSystemPath]
                arguments += (build.flags + module.flags).flatMap { ["-D", $0] }
                if indexing {
                    arguments += ["-index-store-path", output.appendingPathComponent("store").fileSystemPath]
                }
                arguments += ["-c"] + module.arguments(root: root)
                arguments += module.directories.flatMap { sources(in: root, $0) }
                    .map { root.appendingPathComponent($0).fileSystemPath }
                let interface = modulesDirectory.appendingPathComponent("\(module.name).swiftmodule")
                switch module.role {
                case .library:
                    arguments += ["-parse-as-library", "-emit-module", "-emit-module-path", interface.fileSystemPath]
                case .executable:
                    // A test module imports the executable it tests with `@testable import`.
                    arguments += ["-emit-module", "-emit-module-path", interface.fileSystemPath, "-enable-testing"]
                case .mainType:
                    arguments += [
                        "-parse-as-library", "-emit-module", "-emit-module-path", interface.fileSystemPath,
                        "-enable-testing",
                    ]
                case .tests:
                    arguments += ["-parse-as-library"] + testingArguments
                }
                let result = try Toolchain.run(compiler, arguments, in: objects.fileSystemPath)
                try #require(result.status == 0, "swiftc \(arguments.joined(separator: " ")) \(result.failure)")
                warnings[build]! += result.errorOutput.split(whereSeparator: \.isNewline).compactMap { line in
                    warning(line, writtenIn: directory)
                }
                for case .crossImportOverlay(let bystander, let overlay) in module.settings {
                    let declarations = modulesDirectory.appendingPathComponent("\(module.name).swiftcrossimport")
                    try FileManager.default.createDirectory(at: declarations, withIntermediateDirectories: true)
                    try "---\nversion: 1\nmodules:\n  - name: \(overlay)\n".write(
                        to: declarations.appendingPathComponent("\(bystander).swiftoverlay"), atomically: true,
                        encoding: .utf8)
                }
            }
        }
        return warnings.mapValues { $0.sorted() }
    }

    /// A `path:line:column: warning: message` line of `swiftc`'s, its path relative to `directory`.
    private static func warning(_ line: Substring, writtenIn directory: URL) -> Warning? {
        guard let marker = line.range(of: ": warning: ") else {
            return nil
        }
        var location = line[..<marker.lowerBound].split(separator: ":", omittingEmptySubsequences: false)
        var position: Position?
        if location.count > 2, let line = Int(location[location.count - 2]), let column = Int(location.last!) {
            position = Position(line: line, column: column)
            location.removeLast(2)
        }
        // The directory's name is unique, and the path `swiftc` writes before it can be spelled another way.
        var path = location.joined(separator: ":")
        if let inside = path.range(of: directory.lastPathComponent) {
            path = String(path[inside.upperBound...].dropFirst())
        }
        return Warning(
            path: path.replacingOccurrences(of: "\\", with: "/"), position: position,
            message: String(line[marker.upperBound...]))
    }

    /// The Swift sources directly in a directory of `root`, relative to `root`.
    private static func sources(in root: URL, _ directory: String) -> [String] {
        let directoryPath = root.appendingPathComponent(directory).fileSystemPath
        let names = try? FileManager.default.contentsOfDirectory(atPath: directoryPath)
        return (names ?? []).filter { $0.hasSuffix(".swift") }.sorted().map { "\(directory)/\($0)" }
    }

    /// What `swiftc` needs to import XCTest and Swift Testing and expand Swift Testing's macros, where its toolchain
    /// does not find them by itself: SwiftPM passes the same.
    private static func testingArguments() throws -> [String] {
        var arguments: [String] = []
        let plugins = try resourceDirectory().appendingPathComponent("host")
            .appendingPathComponent("plugins").appendingPathComponent("testing")
        if FileManager.default.fileExists(atPath: plugins.fileSystemPath) {
            arguments += ["-plugin-path", plugins.fileSystemPath]
        }
        #if canImport(Darwin)
        let platform = try Toolchain.run("/usr/bin/xcrun", ["--show-sdk-platform-path"])
        try #require(platform.status == 0, "xcrun --show-sdk-platform-path \(platform.failure)")
        let platformPath = String(decoding: platform.output, as: UTF8.self).trimmingCharacters(in: .newlines)
        let developer = URL(fileURLWithPath: platformPath).appendingPathComponent("Developer")
        arguments += [
            "-F", developer.appendingPathComponent("Library").appendingPathComponent("Frameworks").fileSystemPath,
            "-I", developer.appendingPathComponent("usr").appendingPathComponent("lib").fileSystemPath,
        ]
        #elseif os(Windows)
        // The installer puts XCTest and Swift Testing in the platform's Developer/Library, in directories named for
        // their versions, with modules for each architecture in a subdirectory.
        let sdk = try #require(ProcessInfo.processInfo.environment["SDKROOT"], "SDKROOT is not set")
        let library = URL(fileURLWithPath: sdk, isDirectory: true).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Library")
        for installed in try FileManager.default.contentsOfDirectory(atPath: library.fileSystemPath).sorted()
        where installed.hasPrefix("XCTest-") || installed.hasPrefix("Testing-") {
            let modules = library.appendingPathComponent(installed).appendingPathComponent("usr")
                .appendingPathComponent("lib").appendingPathComponent("swift").appendingPathComponent("windows")
            let architectures = try FileManager.default.contentsOfDirectory(atPath: modules.fileSystemPath).sorted()
                .map(modules.appendingPathComponent).filter { directory in
                    var isDirectory: ObjCBool = false
                    return !directory.lastPathComponent.hasSuffix(".swiftmodule")
                        && FileManager.default.fileExists(atPath: directory.fileSystemPath, isDirectory: &isDirectory)
                        && isDirectory.boolValue
                }
            arguments += ([modules] + architectures).flatMap { ["-I", $0.fileSystemPath] }
        }
        #endif
        return arguments
    }

    private static func resourceDirectory() throws -> URL {
        struct TargetInfo: Decodable {
            struct Paths: Decodable {
                let runtimeResourcePath: String
            }

            let paths: Paths
        }
        let info = try JSONDecoder().decode(TargetInfo.self, from: Toolchain.targetInfo.get().output)
        return URL(fileURLWithPath: info.paths.runtimeResourcePath, isDirectory: true)
    }
}

/// The suites that read the fixture scan, nested in it so that one build of it serves them all.
@Suite(.fixtureScan)
struct SharedFixture {}

/// Builds the fixture scan once for the suite it marks, and removes it after the suite.
struct FixtureScanTrait: SuiteTrait, TestScoping {
    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-reachability-\(UUID().uuidString)", isDirectory: true)
        defer {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Issue.record(error, "could not remove the fixture scan's directory")
            }
        }
        let fixture = try await FixtureScan.build(in: directory)
        try await FixtureScan.$current.withValue(fixture) { try await function() }
    }
}

extension Trait where Self == FixtureScanTrait {
    static var fixtureScan: Self { Self() }
}
