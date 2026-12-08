/// A toolchain's `libIndexStore`, loaded for the rest of the process.
public struct IndexStoreLibrary: Sendable {
    /// The file the library was loaded from.
    public let path: String
    let functions: IndexStoreFunctions

    /// Loads the library at `path`.
    public init(path: String) throws {
        self.path = path
        functions = try IndexStoreFunctions(libraryAt: path)
    }

    /// Loads the library of the toolchain the first `swiftc` on `PATH` belongs to, where its `-print-target-info`
    /// puts it.
    public init() throws {
        try self.init(path: Toolchain.indexStoreLibrary())
    }
}
