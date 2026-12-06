import Foundation
import ResourceReferences

/// A first-party file in a format `ResourceFormat` reads, or an entry under the root that could not be examined, and
/// what reading it gave.
struct ResourceFile {
    /// Relative to the root, its components joined by `/`; `.` for the root.
    let path: String
    let contents: Contents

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
                files.append(
                    ResourceFile(
                        components,
                        .unreadable(line: nil, message: "the directory cannot be listed: \(error.localizedDescription)")
                    ))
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
                        files.append(ResourceFile(child, read(entry, as: format)))
                    }
                } catch {
                    let message = "its attributes cannot be read: \(error.localizedDescription)"
                    files.append(ResourceFile(child, .unreadable(line: nil, message: message)))
                }
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    private init(_ components: [String], _ contents: Contents) {
        path = components.isEmpty ? "." : components.joined(separator: "/")
        self.contents = contents
    }

    private static func read(_ file: URL, as format: ResourceFormat) -> Contents {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch {
            return .unreadable(line: nil, message: "the file cannot be read: \(error.localizedDescription)")
        }
        do {
            return .references(try format.classReferences(in: data))
        } catch {
            return .unreadable(line: error.line, message: error.message)
        }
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
    var findings: [Finding] {
        switch contents {
        case .unreadable(let line, let message):
            return [
                Finding(
                    kind: .unreadableResource, path: path, place: line.map(Finding.Place.line) ?? .file,
                    subject: message)
            ]
        case .references(let references):
            return references.compactMap { reference in
                guard case .unresolved(let written) = reference.name else {
                    return nil
                }
                return Finding(
                    kind: .unresolvedClassName, path: path, place: reference.line.map(Finding.Place.line) ?? .file,
                    subject: written)
            }
        }
    }
}
