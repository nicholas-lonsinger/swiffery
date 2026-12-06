import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability

struct SourceFileTests {
    @Test func aFileThatCannotBeReadFailsTheScanWithItsPath() async throws {
        try await withCompiledFile { root, file, contents in
            try FileManager.default.removeItem(at: file)
            try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
            let error = await #expect(throws: ScanError.self) {
                try await Verdicts(scanning: contents, tree: SourceTree(root: root.fileSystemPath))
            }
            let recorded = try #require(contents.units.compactMap(\.mainFile).first)
            #expect(error?.description.contains(recorded) == true)
        }
    }

    @Test func aFileThatChangedAfterTheBuildFailsTheScanWhereItNoLongerDeclaresWhatTheStoreDefines() async throws {
        try await withCompiledFile { root, file, contents in
            try Data("\nfunc compiled() {}\n".utf8).write(to: file)
            let error = await #expect(throws: ScanError.self) {
                try await Verdicts(scanning: contents, tree: SourceTree(root: root.fileSystemPath))
            }
            #expect(error?.description.hasPrefix("Compiled.swift:1:6: ") == true)
        }
    }

    /// Compiles a file declaring `compiled()` into a store, and runs `body` with the root the file is in, the file and
    /// the store's contents.
    private func withCompiledFile(_ body: (URL, URL, IndexStoreContents) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-source-file-\(UUID().uuidString)", isDirectory: true)
        let root = directory.appendingPathComponent("sources", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }
        let file = root.appendingPathComponent("Compiled.swift")
        try Data("func compiled() {}\n".utf8).write(to: file)
        let store = directory.appendingPathComponent("store").fileSystemPath
        let compilation = try Toolchain.run(
            Toolchain.swiftcOnPath(),
            [
                "-parse-as-library", "-module-name", "Compiled", "-c", file.fileSystemPath,
                "-o", directory.appendingPathComponent("Compiled.o").fileSystemPath, "-index-store-path", store,
            ],
            in: directory.fileSystemPath)
        try #require(compilation.status == 0, "swiftc \(compilation.failure)")
        try await body(root, file, IndexStoreLibrary().readStore(at: store, includingSystemRecords: false))
    }
}
