import Foundation
import Testing

@testable import IndexStoreReader

/// The sources in `Fixtures`, compiled by `swiftc` into an index store in a temporary directory.
struct FixtureStore: Sendable {
    @TaskLocal static var current: FixtureStore?

    let directory: String
    let store: String
    /// What `swiftc -print-target-info` reports as the target.
    let triple: String
    let shapesSource: String
    let shapesObject: String
    let shapesModule: String
    let appSource: String
    let appObject: String
    let library: IndexStoreLibrary
    /// The store's contents, system records included.
    let contents: IndexStoreContents

    static func build(in directory: URL) throws -> FixtureStore {
        let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
        let modules = directory.appendingPathComponent("modules")
        let objects = directory.appendingPathComponent("objects")
        for output in [modules, objects] {
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        }
        let store = directory.appendingPathComponent("store").fileSystemPath
        let shapesSource = fixtures.appendingPathComponent("Shapes").appendingPathComponent("Shapes.swift")
        let shapesObject = objects.appendingPathComponent("Shapes.o")
        let shapesModule = modules.appendingPathComponent("Shapes.swiftmodule")
        let appSource = fixtures.appendingPathComponent("App").appendingPathComponent("App.swift")
        let appObject = objects.appendingPathComponent("App.o")

        let compiler = try Toolchain.swiftcOnPath()
        func swiftc(_ arguments: [String]) throws -> Data {
            let (status, output) = try Toolchain.run(compiler, arguments, in: directory.fileSystemPath)
            try #require(status == 0, "swiftc \(arguments.joined(separator: " ")) exited with status \(status)")
            return output
        }
        _ = try swiftc([
            "-parse-as-library", "-module-name", "Shapes", "-c", shapesSource.fileSystemPath,
            "-o", shapesObject.fileSystemPath, "-emit-module", "-emit-module-path", shapesModule.fileSystemPath,
            "-index-store-path", store,
        ])
        _ = try swiftc([
            "-parse-as-library", "-module-name", "App", "-I", modules.fileSystemPath, "-c", appSource.fileSystemPath,
            "-o", appObject.fileSystemPath, "-index-store-path", store,
        ])
        let info = try JSONDecoder().decode(TargetInfo.self, from: swiftc(["-print-target-info"]))

        let library = try IndexStoreLibrary()
        return FixtureStore(
            directory: directory.fileSystemPath,
            store: store,
            triple: info.target.triple,
            shapesSource: shapesSource.fileSystemPath,
            shapesObject: shapesObject.fileSystemPath,
            shapesModule: shapesModule.fileSystemPath,
            appSource: appSource.fileSystemPath,
            appObject: appObject.fileSystemPath,
            library: library,
            contents: try library.readStore(at: store, includingSystemRecords: true))
    }

    private struct TargetInfo: Decodable {
        struct Target: Decodable {
            let triple: String
        }

        let target: Target
    }
}

/// Builds the fixture store once for the suite it marks, and removes it after the suite.
struct FixtureStoreTrait: SuiteTrait, TestScoping {
    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-tests-\(UUID().uuidString)", isDirectory: true)
        defer {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Issue.record(error, "could not remove the fixture store's directory")
            }
        }
        let fixture = try FixtureStore.build(in: directory)
        try await FixtureStore.$current.withValue(fixture) { try await function() }
    }
}

extension Trait where Self == FixtureStoreTrait {
    static var fixtureStore: Self { Self() }
}
