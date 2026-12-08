import Foundation
import ResourceReferences

/// A first-party file in a format `ResourceFormat` reads, or an entry under the root that could not be examined, and
/// what reading it gave.
struct ResourceFile {
    /// Relative to the root, its components joined by `/`; `.` for the root.
    let path: String
    let contents: Contents
    /// The digest of the file's contents, when it could be read.
    let digest: ContentDigest?

    enum Contents {
        case references([ClassReference])
        /// The file could not be read or parsed, the directory could not be listed, or the entry's attributes could
        /// not be read: why, with the line the reader found the problem on when it says.
        case unreadable(line: Int?, message: String)
    }

    /// Each file `walked` holds in a format `ResourceFormat` reads, and each entry it holds that could not be
    /// examined, sorted by path.
    static func read(_ walked: [SourceTree.Entry]) -> [ResourceFile] {
        walked.compactMap { entry -> ResourceFile? in
            switch entry {
            case .file(let file):
                ResourceFormat(fileName: file.url.lastPathComponent).map { read(file, as: $0) }
            case .unexamined(let path, let reason):
                ResourceFile(path, .unreadable(line: nil, message: reason))
            }
        }.sorted { $0.path < $1.path }
    }

    private init(_ path: String, _ contents: Contents, digest: ContentDigest? = nil) {
        self.path = path
        self.contents = contents
        self.digest = digest
    }

    private static func read(_ file: SourceTree.File, as format: ResourceFormat) -> ResourceFile {
        let data: Data
        do {
            data = try Data(contentsOf: file.url)
        } catch {
            let message = "the file cannot be read: \(SourceTree.reason(error))"
            return ResourceFile(file.path, .unreadable(line: nil, message: message))
        }
        let contents: Contents
        do {
            contents = .references(try format.classReferences(in: data))
        } catch {
            contents = .unreadable(line: error.line, message: error.message)
        }
        return ResourceFile(file.path, contents, digest: ContentDigest(of: data))
    }

    /// The class names the file holds.
    var classNames: [ClassName] {
        switch contents {
        case .references(let references): references.map(\.name)
        case .unreadable: []
        }
    }

    /// What the report says about the file: why it could not be read, or each class name in it that no declaration can
    /// be matched to.
    var notes: [Note] {
        switch contents {
        case .unreadable(let line, let message):
            return [
                Note(
                    kind: .unreadableResource, path: path, place: line.map(Finding.Place.line) ?? .file,
                    subject: message)
            ]
        case .references(let references):
            return references.compactMap { reference in
                guard case .unresolved(let written) = reference.name else {
                    return nil
                }
                return Note(
                    kind: .unresolvedClassName, path: path, place: reference.line.map(Finding.Place.line) ?? .file,
                    subject: written)
            }
        }
    }
}
