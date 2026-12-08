import Foundation
import Testing

@testable import IndexStoreReader

/// What the built `swiffery` prints and exits with, run on the fixtures in `Fixtures`: the programs `Clean`, whose
/// report lists nothing, `Unused`, whose report lists a function, and `Dropped`, whose report lists only a file its
/// build does not compile, each compiled into an index store of its own and its scans' root, each a file `main.swift`
/// with different contents; `Platforms`, two builds of one checkout; and `Unjudged`, whose report lists only code that
/// leaves its file's imports unjudged.
@Suite(.fixtureStores)
struct ExitStatusTests {
    let fixtures: FixtureStores

    init() throws {
        fixtures = try #require(FixtureStores.current)
    }

    @Test func aScanWhoseReportListsNothingExits0() throws {
        let scan = try swiffery(["scan"] + fixtures.scanning(.clean))
        #expect(scan.status == 0, "\(scan.errorOutput)")
        #expect(!scan.output.isEmpty)
    }

    @Test func aScanWhoseReportListsSomethingExits1() throws {
        let scan = try swiffery(["scan"] + fixtures.scanning(.unused))
        #expect(scan.status == 1, "\(scan.errorOutput)")
        #expect(String(decoding: scan.output, as: UTF8.self).contains("main.swift:1:6: "))
    }

    @Test func aScanWhoseReportListsOnlyAFileItsBuildDidNotCompileExits1() throws {
        let scan = try swiffery(["scan"] + fixtures.scanning(.dropped))
        #expect(scan.status == 1, "\(scan.errorOutput)")
        let listed = scan.lines.filter { !$0.isEmpty && !$0.hasSuffix(":") }
        #expect(listed == ["Dropped.swift: Swift file"])
        let section = try #require(scan.lines.firstIndex(of: "Swift files this build did not compile:"))
        #expect(scan.lines.dropFirst(section + 1).first == "Dropped.swift: Swift file")
        let excluded = try swiffery(["scan"] + fixtures.scanning(.dropped) + ["--exclude", "Dropped.swift"])
        #expect(excluded.status == 0, "\(excluded.errorOutput)")
    }

    @Test func aScanWhoseReportListsOnlyCodeThatLeavesImportsUnjudgedExits1() throws {
        let scan = try swiffery(["scan"] + fixtures.scanningUnjudged)
        #expect(scan.status == 1, "\(scan.errorOutput)")
        let listed = scan.lines.filter { !$0.isEmpty && !$0.hasSuffix(":") }
        let line =
            "App/main.swift:4:26: member 'rawValue' of a value whose type is not written, until the type is written"
        #expect(listed == [line])
        let section = try #require(scan.lines.firstIndex(of: "Code that leaves its file's imports unjudged:"))
        #expect(scan.lines.dropFirst(section + 1).first == line)
        let excluded = try swiffery(["scan"] + fixtures.scanningUnjudged + ["--exclude", "App"])
        #expect(excluded.status == 0, "\(excluded.errorOutput)")
    }

    @Test func aScanWritingAVerdictFileExits0AndPrintsNoReport() throws {
        let file = fixtures.file("written.json")
        let scan = try swiffery(["scan"] + fixtures.scanning(.unused) + ["--verdicts", file])
        #expect(scan.status == 0, "\(scan.errorOutput)")
        #expect(scan.output.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file))
    }

    @Test func combiningOneFileExits1AndPrintsItsScansReport() throws {
        let file = fixtures.file("combined.json")
        try #require(swiffery(["scan"] + fixtures.scanning(.unused) + ["--verdicts", file]).status == 0)
        let combine = try swiffery(["combine", file])
        #expect(combine.status == 1, "\(combine.errorOutput)")
        let scan = try swiffery(["scan"] + fixtures.scanning(.unused))
        #expect(combine.output == scan.output)
        #expect(scan.lines.contains("Undecided, as code this build did not compile may use them:"))
    }

    @Test func combiningTwoFilesHeadsTheUndecidedSectionWithTheirCount() throws {
        let files = try FixtureStores.PlatformBuild.allCases.map { build in
            let file = fixtures.file("\(build.rawValue)-headed.json")
            try #require(swiffery(["scan"] + fixtures.scanning(build) + ["--verdicts", file]).status == 0)
            return file
        }
        let combine = try swiffery(["combine"] + files)
        #expect(combine.status == 0, "\(combine.errorOutput)")
        #expect(combine.lines.contains("Undecided, as code none of the 2 builds compiled may use them:"))
        #expect(!combine.lines.contains { $0.contains("this build") })
    }

    /// `Probe`, which only the first build compiles, is the one code that calls `forProbe()`.
    @Test func oneTestModuleListServesBuildsWithoutTheModule() throws {
        func scans(testModules: [FixtureStores.PlatformBuild: [String]]) throws -> [String] {
            try FixtureStores.PlatformBuild.allCases.map { build in
                let names = testModules[build, default: []]
                let file = fixtures.file("\(build.rawValue)-\(names.joined(separator: "-")).json")
                let testModules = names.flatMap { ["--test-module", $0] }
                let scan = try swiffery(["scan"] + fixtures.scanning(build) + testModules + ["--verdicts", file])
                #expect(scan.status == 0, "\(scan.errorOutput)")
                return file
            }
        }
        let oneList = try swiffery(["combine"] + scans(testModules: [.first: ["Probe"], .second: ["Probe"]]))
        let perBuild = try swiffery(["combine"] + scans(testModules: [.first: ["Probe"]]))
        #expect(oneList.status == 1, "\(oneList.errorOutput)")
        #expect(oneList.output == perBuild.output)
        let section = try #require(oneList.lines.firstIndex(of: "Used only by tests or debug-only code:"))
        #expect(oneList.lines.dropFirst(section + 1).first == "Shared/Shared.swift:3:13: function 'forProbe()'")
    }

    @Test func combiningRefusesATestModuleNoBuildHas() throws {
        let files = try FixtureStores.PlatformBuild.allCases.map { build in
            let file = fixtures.file("\(build.rawValue)-missing.json")
            let scan = try swiffery(
                ["scan"] + fixtures.scanning(build) + ["--test-module", "Missing", "--verdicts", file])
            #expect(scan.status == 0, "\(scan.errorOutput)")
            return file
        }
        let combine = try swiffery(["combine"] + files)
        #expect(combine.status == 2)
        #expect(combine.output.isEmpty)
        #expect(combine.errorOutput.contains("Missing"))
    }

    @Test func aScanPrintingItsReportRefusesATestModuleItsStoreLacks() throws {
        let scan = try swiffery(["scan"] + fixtures.scanning(.second) + ["--test-module", "Probe"])
        #expect(scan.status == 2)
        #expect(scan.output.isEmpty)
        #expect(scan.errorOutput.contains("Probe"))
    }

    @Test func aBadArgumentExits2() throws {
        let scan = try swiffery(["scan", "--no-such-option"] + fixtures.scanning(.clean))
        #expect(scan.status == 2)
        #expect(scan.output.isEmpty)
        #expect(scan.errorOutput.contains("--no-such-option"))
    }

    @Test func aMissingStoreExits2() throws {
        let missing = fixtures.file("missing-store")
        let scan = try swiffery(["scan", "--index-store", missing, "--root", fixtures.root(.clean)])
        #expect(scan.status == 2)
        #expect(scan.output.isEmpty)
        #expect(scan.errorOutput.contains(missing))
    }

    @Test func aVerdictFileNamesTheVersionThatWroteIt() throws {
        let version = try swiffery(["--version"])
        #expect(version.status == 0, "\(version.errorOutput)")
        let name = try #require(version.lines.first)
        #expect(version.lines == [name, ""])
        let numbers = name.split(separator: ".", omittingEmptySubsequences: false)
        #expect(numbers.count == 3 && numbers.allSatisfy { !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } })
        let file = fixtures.file("versioned.json")
        try #require(swiffery(["scan"] + fixtures.scanning(.clean) + ["--verdicts", file]).status == 0)
        #expect(try verdictFile(at: file)["version"] as? String == name)
    }

    @Test func combiningAFileAnotherVersionWroteExits2() throws {
        let current = fixtures.file("current.json")
        let older = fixtures.file("older.json")
        try #require(swiffery(["scan"] + fixtures.scanning(.clean) + ["--verdicts", current]).status == 0)
        var file = try verdictFile(at: current)
        let version = try #require(file["version"] as? String)
        file["version"] = "0.1.0"
        try JSONSerialization.data(withJSONObject: file).write(to: URL(fileURLWithPath: older))
        let combine = try swiffery(["combine", current, older])
        #expect(combine.status == 2)
        #expect(combine.output.isEmpty)
        #expect(combine.errorOutput.contains(older))
        #expect(combine.errorOutput.contains("swiffery 0.1.0"))
        #expect(combine.errorOutput.contains("swiffery \(version)"))
    }

    @Test func combiningScansThatReadAFileDifferentlyExits2() throws {
        let clean = fixtures.file("clean.json")
        let unused = fixtures.file("unused.json")
        try #require(swiffery(["scan"] + fixtures.scanning(.clean) + ["--verdicts", clean]).status == 0)
        try #require(swiffery(["scan"] + fixtures.scanning(.unused) + ["--verdicts", unused]).status == 0)
        let combine = try swiffery(["combine", clean, unused])
        #expect(combine.status == 2)
        #expect(combine.output.isEmpty)
        #expect(combine.errorOutput.contains("main.swift"))
    }

    /// Runs the `swiffery` that `swift test` built beside these tests.
    private func swiffery(_ arguments: [String]) throws -> Toolchain.Run {
        #if canImport(Darwin)
        // The tests are a bundle that a runner of the toolchain's loads.
        let products = Bundle(for: Marker.self).bundleURL.deletingLastPathComponent()
        #else
        let products = try #require(Bundle.main.executableURL).deletingLastPathComponent()
        #endif
        #if os(Windows)
        let name = "swiffery.exe"
        #else
        let name = "swiffery"
        #endif
        let executable = products.appendingPathComponent(name).fileSystemPath
        try #require(FileManager.default.isExecutableFile(atPath: executable), "no swiffery at \(executable)")
        return try Toolchain.run(executable, arguments)
    }

    /// The top-level object of the verdict file at `path`.
    private func verdictFile(at path: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any])
    }
}

#if canImport(Darwin)
private final class Marker {}
#endif

extension Toolchain.Run {
    /// The lines of what the run wrote to standard output.
    fileprivate var lines: [String] {
        String(decoding: output, as: UTF8.self).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map(String.init)
    }
}

/// The programs in `Fixtures`, each compiled by `swiftc` into an index store in a temporary directory.
struct FixtureStores: Sendable {
    @TaskLocal static var current: FixtureStores?

    enum Program: String, CaseIterable {
        case clean = "Clean"
        case unused = "Unused"
        case dropped = "Dropped"
    }

    /// The builds of `Platforms`: both compile the library `Shared` and the program `App`, and the first the program
    /// `Probe` besides.
    enum PlatformBuild: String, CaseIterable {
        case first
        case second

        /// Each module's name, and whether it is a library.
        var modules: [(name: String, isLibrary: Bool)] {
            [("Shared", true), ("App", false)] + (self == .first ? [("Probe", false)] : [])
        }
    }

    /// The modules of `Unjudged`, which one build compiles: `App` imports `Extra`, which only `Probe` needs, and
    /// names a member on a value whose type it does not write.
    static let unjudgedModules: [(name: String, isLibrary: Bool)] = [
        ("Extra", true), ("Seasons", true), ("App", false), ("Probe", false),
    ]

    static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")

    let directory: URL

    static func build(in directory: URL) throws -> FixtureStores {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stores = FixtureStores(directory: directory)
        let compiler = try Toolchain.swiftcOnPath()
        for program in Program.allCases {
            let source = fixtures.appendingPathComponent(program.rawValue).appendingPathComponent("main.swift")
            let arguments = [
                "-module-name", program.rawValue, "-c", source.fileSystemPath,
                "-o", directory.appendingPathComponent("\(program.rawValue).o").fileSystemPath,
                "-index-store-path", stores.store(program),
            ]
            let result = try Toolchain.run(compiler, arguments, in: directory.fileSystemPath)
            try #require(result.status == 0, "swiftc \(arguments.joined(separator: " ")) \(result.failure)")
        }
        for build in PlatformBuild.allCases {
            try compile(
                build.modules, of: "Platforms", into: directory.appendingPathComponent(build.rawValue),
                store: stores.store(build), with: compiler)
        }
        try compile(
            unjudgedModules, of: "Unjudged", into: directory.appendingPathComponent("unjudged"),
            store: stores.unjudgedStore, with: compiler)
        return stores
    }

    /// Compiles `modules`, in order, each from the directory of its name in the directory `fixture` of `Fixtures`, a
    /// library from the file of its name and a program from its `main.swift`, writing their output to `output` and
    /// their records to `store`.
    private static func compile(
        _ modules: [(name: String, isLibrary: Bool)], of fixture: String, into output: URL, store: String,
        with compiler: String
    ) throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for (name, isLibrary) in modules {
            let source = fixtures.appendingPathComponent(fixture).appendingPathComponent(name)
                .appendingPathComponent(isLibrary ? "\(name).swift" : "main.swift")
            var arguments = ["-module-name", name, "-I", output.fileSystemPath]
            if isLibrary {
                arguments += [
                    "-parse-as-library", "-emit-module",
                    "-emit-module-path", output.appendingPathComponent("\(name).swiftmodule").fileSystemPath,
                ]
            }
            arguments += [
                "-c", source.fileSystemPath, "-o", output.appendingPathComponent("\(name).o").fileSystemPath,
                "-index-store-path", store,
            ]
            let result = try Toolchain.run(compiler, arguments, in: output.fileSystemPath)
            try #require(result.status == 0, "swiftc \(arguments.joined(separator: " ")) \(result.failure)")
        }
    }

    func store(_ program: Program) -> String {
        file("\(program.rawValue)-store")
    }

    func root(_ program: Program) -> String {
        Self.fixtures.appendingPathComponent(program.rawValue).fileSystemPath
    }

    /// The arguments of `swiffery scan` that scan `program`'s store.
    func scanning(_ program: Program) -> [String] {
        ["--index-store", store(program), "--root", root(program)]
    }

    func store(_ build: PlatformBuild) -> String {
        file("\(build.rawValue)-store")
    }

    /// The arguments of `swiffery scan` that scan `build`'s store.
    func scanning(_ build: PlatformBuild) -> [String] {
        ["--index-store", store(build), "--root", Self.fixtures.appendingPathComponent("Platforms").fileSystemPath]
    }

    var unjudgedStore: String {
        file("unjudged-store")
    }

    /// The arguments of `swiffery scan` that scan `Unjudged`'s store.
    var scanningUnjudged: [String] {
        ["--index-store", unjudgedStore, "--root", Self.fixtures.appendingPathComponent("Unjudged").fileSystemPath]
    }

    /// A path in the temporary directory.
    func file(_ name: String) -> String {
        directory.appendingPathComponent(name).fileSystemPath
    }
}

/// Builds the fixture stores once for the suite it marks, and removes them after the suite.
struct FixtureStoresTrait: SuiteTrait, TestScoping {
    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-tests-\(UUID().uuidString)", isDirectory: true)
        defer {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Issue.record(error, "could not remove the fixture stores' directory")
            }
        }
        let fixtures = try FixtureStores.build(in: directory)
        try await FixtureStores.$current.withValue(fixtures) { try await function() }
    }
}

extension Trait where Self == FixtureStoresTrait {
    static var fixtureStores: Self { Self() }
}
