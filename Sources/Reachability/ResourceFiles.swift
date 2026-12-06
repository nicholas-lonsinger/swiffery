import Foundation
import ResourceReferences

/// A first-party file in a format `ResourceFormat` reads, or a directory under the root that could not be listed, and
/// what reading it gave.
struct ResourceFile {
    /// Relative to the root, its components joined by `/`; `.` for the root.
    let path: String
    let contents: Contents

    enum Contents {
        case references([ClassReference])
        /// The file could not be read or parsed, or the directory could not be listed: why, with the line the reader
        /// found the problem on when it says.
        case unreadable(line: Int?, message: String)
    }

    /// Every first-party file under `tree`'s root in a format `ResourceFormat` reads, and every directory there that
    /// could not be listed, sorted by path. A symbolic link to a directory is not followed.
    static func read(in tree: SourceTree) -> [ResourceFile] {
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
            for entry in entries {
                let name = entry.lastPathComponent
                let values = try? entry.resourceValues(forKeys: Set(keys))
                if values?.isDirectory == true, values?.isSymbolicLink != true {
                    let child = components + [name]
                    if !SourceTree.holdsBuildOutput(child[...]) {
                        pending.append((entry, child))
                    }
                } else if let format = ResourceFormat(fileName: name) {
                    files.append(ResourceFile(components + [name], read(entry, as: format)))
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
            return [Finding(kind: .unreadableResource, path: path, line: line, column: nil, subject: message)]
        case .references(let references):
            return references.compactMap { reference in
                guard case .unresolved(let written) = reference.name else {
                    return nil
                }
                return Finding(
                    kind: .unresolvedClassName, path: path, line: reference.line, column: nil, subject: written)
            }
        }
    }
}
