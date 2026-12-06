import Foundation
import SourceFacts

/// Reads and parses first-party files, as many at once as the machine has processors.
enum SourceParsing {
    // swift-syntax's parser, and the visitors that read its tree, recurse once for each link of a postfix chain such
    // as `a.b.c`. In a debug build a 500-link chain overflows 512 KiB, the stack of Darwin's secondary threads and of
    // the cooperative pool's; 64 MiB parses 20,000 links, more than swiftc 6.4 compiles.
    static let stackSize = 64 << 20

    /// The facts of each file, in the order of `files`.
    ///
    /// - Throws: `ScanError` naming a file that cannot be read.
    static func facts(of files: [StoreModel.File]) async throws -> [FileFacts] {
        try await withThrowingTaskGroup(of: (Int, FileFacts).self) { group in
            var pending = files.enumerated().makeIterator()
            func parseNext() {
                if let (index, file) = pending.next() {
                    group.addTask { (index, try await facts(of: file)) }
                }
            }
            for _ in 0..<ProcessInfo.processInfo.activeProcessorCount {
                parseNext()
            }
            var parsed: [(Int, FileFacts)] = []
            while let result = try await group.next() {
                parsed.append(result)
                parseNext()
            }
            return parsed.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// The facts of one file, parsed on a thread of its own whose stack is `stackSize`.
    private static func facts(of file: StoreModel.File) async throws -> FileFacts {
        try await withCheckedThrowingContinuation { continuation in
            let thread = Thread {
                continuation.resume(with: Result { FileFacts(parsing: try read(file)) })
            }
            thread.stackSize = stackSize
            thread.start()
        }
    }

    private static func read(_ file: StoreModel.File) throws -> String {
        do {
            return String(decoding: try Data(contentsOf: URL(fileURLWithPath: file.storedPath)), as: UTF8.self)
        } catch {
            throw ScanError("cannot read the source file \(file.storedPath): \(error.localizedDescription)")
        }
    }
}
