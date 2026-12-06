/// A failure to find or load `libIndexStore`, or to read a store with it.
public struct IndexStoreError: Error, CustomStringConvertible {
    public let description: String

    init(_ description: String) {
        self.description = description
    }
}
