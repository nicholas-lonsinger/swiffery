import Foundation
import Testing

@testable import IndexStoreReader

/// The status the built `swiffery` exits with, run on the programs in `Fixtures`: `Clean`, whose report lists nothing,
/// and `Unused`, whose report lists a function. Each is compiled into an index store of its own and is its scans' root,
/// and both are a file `main.swift` with different contents.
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
        #expect(try combine.output == swiffery(["scan"] + fixtures.scanning(.unused)).output)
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
}

#if canImport(Darwin)
private final class Marker {}
#endif

/// The programs in `Fixtures`, each compiled by `swiftc` into an index store in a temporary directory.
struct FixtureStores: Sendable {
    @TaskLocal static var current: FixtureStores?

    enum Program: String, CaseIterable {
        case clean = "Clean"
        case unused = "Unused"
    }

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
        return stores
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
