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

    /// Loads the library of the toolchain that `swiftc` belongs to, where its `-print-target-info` puts it.
    ///
    /// - Parameter swiftc: The compiler to ask; `nil` for the first `swiftc` on `PATH`.
    public init(swiftc: String? = nil) throws {
        try self.init(path: Toolchain.indexStoreLibrary(swiftc: swiftc ?? Toolchain.swiftcOnPath()))
    }
}
