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

    /// Every first-party file under `tree`'s root in a format `ResourceFormat` reads, and every entry there that could
    /// not be examined, sorted by path. A symbolic link to a directory is not followed.
    ///
    /// - Parameter compiled: The first-party files the store compiled, relative to the root.
    static func read(in tree: SourceTree, compiled: [String]) -> [ResourceFile] {
        let compiledDirectories = Set(
            compiled.flatMap { path in
                let components = path.split(separator: "/")
                return components.indices.dropFirst().map { components[..<$0].joined(separator: "/") }
            })
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        var files: [ResourceFile] = []
        var pending = [(directory: URL(fileURLWithPath: tree.root, isDirectory: true), components: [String]())]
        while let (directory, components) = pending.popLast() {
            let entries: [URL]
            do {
                entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)
            } catch {
                let message = "the directory cannot be listed: \(reason(error))"
                files.append(ResourceFile(components, .unreadable(line: nil, message: message)))
                continue
            }
            if !components.isEmpty, entries.contains(where: { $0.lastPathComponent == ".git" }),
                !compiledDirectories.contains(components.joined(separator: "/"))
            {
                continue
            }
            for entry in entries {
                let name = entry.lastPathComponent
                let child = components + [name]
                do {
                    let values = try entry.resourceValues(forKeys: Set(keys))
                    if values.isDirectory == true, values.isSymbolicLink != true {
                        if try !SourceTree.holdsBuildOutput(entry) {
                            pending.append((entry, child))
                        }
                    } else if let format = ResourceFormat(fileName: name) {
                        files.append(read(entry, as: format, at: child))
                    }
                } catch {
                    let message = "its attributes cannot be read: \(reason(error))"
                    files.append(ResourceFile(child, .unreadable(line: nil, message: message)))
                }
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    private init(_ components: [String], _ contents: Contents, digest: ContentDigest? = nil) {
        path = components.isEmpty ? "." : components.joined(separator: "/")
        self.contents = contents
        self.digest = digest
    }

    private static func read(_ file: URL, as format: ResourceFormat, at components: [String]) -> ResourceFile {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch {
            let message = "the file cannot be read: \(reason(error))"
            return ResourceFile(components, .unreadable(line: nil, message: message))
        }
        let contents: Contents
        do {
            contents = .references(try format.classReferences(in: data))
        } catch {
            contents = .unreadable(line: error.line, message: error.message)
        }
        return ResourceFile(components, contents, digest: ContentDigest(of: data))
    }

    /// Why a file system call failed, as its error's domain and code: two scans of one checkout on different hosts, or
    /// in different languages, describe one failure alike.
    static func reason(_ error: any Error) -> String {
        let error = error as NSError
        return "error \(error.code) of \(error.domain)"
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
