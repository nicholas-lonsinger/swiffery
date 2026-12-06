import Foundation
import Testing

@testable import IndexStoreReader

/// The index record the first `swiftc` on `PATH` writes for `source`, compiled as a library.
func indexRecord(compiling source: String, includingLocals: Bool = false) throws -> IndexRecord {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("swiffery-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer {
        do {
            try FileManager.default.removeItem(at: directory)
        } catch {
            Issue.record(error, "could not remove the fixture store's directory")
        }
    }
    let file = directory.appendingPathComponent("Fixture.swift")
    try Data(source.utf8).write(to: file)
    let store = directory.appendingPathComponent("store").fileSystemPath
    let compilation = try Toolchain.run(
        Toolchain.swiftcOnPath(),
        [
            "-parse-as-library", "-module-name", "Fixture", "-c", file.fileSystemPath,
            "-o", directory.appendingPathComponent("Fixture.o").fileSystemPath, "-index-store-path", store,
        ] + (includingLocals ? ["-Xfrontend", "-index-include-locals"] : []),
        in: directory.fileSystemPath)
    try #require(compilation.status == 0, "swiftc \(compilation.failure)")
    let contents = try IndexStoreLibrary().readStore(at: store, includingSystemRecords: false)
    return try #require(contents.records.first)
}
