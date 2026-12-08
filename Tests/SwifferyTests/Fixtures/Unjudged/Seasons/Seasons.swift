// Deleting `App`'s `import Extra` would keep `Extra` loaded.
@_exported import Extra

public enum Season: String {
    case spring
}

public func seasons() -> [Season] {
    [.spring]
}
