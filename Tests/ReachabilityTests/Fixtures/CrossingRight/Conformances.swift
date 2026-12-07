extension RightProbed: Probe {}

public protocol Resizing {
    func resize(_ value: Int, by factor: Int) -> Int
}

extension Resizer: Resizing {}

public func resizing(_ resizer: some Resizing) -> Int {
    resizer.resize(1, by: 2)
}
