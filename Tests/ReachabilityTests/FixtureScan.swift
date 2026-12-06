import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability
import ResourceReferences

/// The modules in `Fixtures`, compiled by `swiftc` into an index store for each build, and the scan of each store.
///
/// The fixtures are copied to a temporary directory, which is the scans' root, so that a file can be compiled and then
/// deleted, as an incremental build leaves its unit behind.
struct FixtureScan: Sendable {
    @TaskLocal static var current: FixtureScan?

    /// A build the fixtures compile in, into a store of its own.
    enum Build: String, Sendable, CaseIterable {
        /// With `-D DEBUG`, as the stores the scan reads usually are: every module compiles in it.
        case debug
        /// Without `DEBUG`: the modules whose findings depend on it compile in it too.
        case release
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

        let name: String
        let directories: [String]
        let role: Role
        /// The compilation flags it sets besides `DEBUG`.
        let flags: [String]
        let builds: Set<Build>

        init(
            name: String, directory: String, role: Role, alsoCompiling otherDirectories: [String] = [],
            flags: [String] = [], builds: Set<Build> = [.debug]
        ) {
            self.name = name
            directories = [directory] + otherDirectories
            self.role = role
            self.flags = flags
            self.builds = builds
        }
    }

    /// In the order they compile.
    static let modules: [Module] = {
        var modules = [
            Module(name: "Dependency", directory: "SourcePackages/checkouts/Dependency", role: .library),
            Module(name: "Library", directory: "Library", role: .library, alsoCompiling: ["DerivedSources.noindex"]),
            Module(name: "TwinA", directory: "Twin", role: .library),
            Module(name: "TwinB", directory: "Twin", role: .library, alsoCompiling: ["TwinB"], flags: ["TWIN_B"]),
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
        ]
        #if canImport(ObjectiveC)
        modules.append(Module(name: "ObjCTool", directory: "ObjCTool", role: .executable))
        modules.append(Module(name: "LegacyApp", directory: "LegacyApp", role: .mainType))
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
    static let resourcePaths: [String] = {
        func files(in directory: String) -> [String] {
            let directoryURL = directory.isEmpty ? fixtures : fixtures.appendingPathComponent(directory)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directoryURL.fileSystemPath)) ?? []
            return names.flatMap { name in
                let path = directory.isEmpty ? name : "\(directory)/\(name)"
                var isDirectory: ObjCBool = false
                _ = FileManager.default.fileExists(
                    atPath: fixtures.appendingPathComponent(path).fileSystemPath, isDirectory: &isDirectory)
                return isDirectory.boolValue ? files(in: path) : ResourceFormat(fileName: name) == nil ? [] : [path]
            }
        }
        return files(in: "").sorted()
    }()

    /// A Library source the build writes, compiles and deletes.
    static let deletedSource = "Library/Deleted.swift"

    static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")

    /// Where the fixtures were copied: the scans' root.
    let root: String
    /// What the debug build's store holds.
    let contents: IndexStoreContents
    let scans: [Build: Scan]

    /// The scan of the debug build's store.
    var scan: Scan {
        scans[.debug]!
    }

    static func build(in directory: URL) async throws -> FixtureScan {
        let root = directory.appendingPathComponent("sources")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixtures, to: root)
        let deleted = root.appendingPathComponent(deletedSource)
        try "public typealias Deleted = NamedOnlyByADeletedFile\n".write(to: deleted, atomically: true, encoding: .utf8)

        let compiler = try Toolchain.swiftcOnPath()
        let testingArguments = try Self.testingArguments(swiftc: compiler)
        for build in Build.allCases {
            let output = directory.appendingPathComponent(build.rawValue)
            let modulesDirectory = output.appendingPathComponent("modules")
            try FileManager.default.createDirectory(at: modulesDirectory, withIntermediateDirectories: true)
            for module in modules where module.builds.contains(build) {
                let objects = output.appendingPathComponent("objects").appendingPathComponent(module.name)
                try FileManager.default.createDirectory(at: objects, withIntermediateDirectories: true)
                var arguments = ["-module-name", module.name, "-I", modulesDirectory.fileSystemPath]
                arguments += ((build == .debug ? ["DEBUG"] : []) + module.flags).flatMap { ["-D", $0] }
                arguments += ["-index-store-path", output.appendingPathComponent("store").fileSystemPath, "-c"]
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
            }
        }
        try FileManager.default.removeItem(at: deleted)

        let tree = try SourceTree(root: root.fileSystemPath)
        var contents: [Build: IndexStoreContents] = [:]
        var scans: [Build: Scan] = [:]
        for build in Build.allCases {
            let store = directory.appendingPathComponent(build.rawValue).appendingPathComponent("store")
            contents[build] = try IndexStoreLibrary().readStore(at: store.fileSystemPath, includingSystemRecords: false)
            let testModules = namedTestModules.filter { name in
                modules.contains { $0.name == name && $0.builds.contains(build) }
            }
            scans[build] = try await Scan(store: contents[build]!, tree: tree, testModules: testModules)
        }
        return FixtureScan(root: root.fileSystemPath, contents: contents[.debug]!, scans: scans)
    }

    /// The Swift sources directly in a directory of `root`, relative to `root`.
    private static func sources(in root: URL, _ directory: String) -> [String] {
        let directoryPath = root.appendingPathComponent(directory).fileSystemPath
        let names = try? FileManager.default.contentsOfDirectory(atPath: directoryPath)
        return (names ?? []).filter { $0.hasSuffix(".swift") }.sorted().map { "\(directory)/\($0)" }
    }

    /// What `swiftc` needs to import XCTest and Swift Testing and expand Swift Testing's macros, where its toolchain
    /// does not find them by itself: SwiftPM passes the same.
    private static func testingArguments(swiftc: String) throws -> [String] {
        var arguments: [String] = []
        let plugins = try resourceDirectory(swiftc: swiftc).appendingPathComponent("host")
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

    private static func resourceDirectory(swiftc: String) throws -> URL {
        struct TargetInfo: Decodable {
            struct Paths: Decodable {
                let runtimeResourcePath: String
            }

            let paths: Paths
        }
        let result = try Toolchain.run(swiftc, ["-print-target-info"])
        try #require(result.status == 0, "swiftc -print-target-info \(result.failure)")
        let info = try JSONDecoder().decode(TargetInfo.self, from: result.output)
        return URL(fileURLWithPath: info.paths.runtimeResourcePath, isDirectory: true)
    }
}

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
