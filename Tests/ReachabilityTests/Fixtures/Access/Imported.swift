// Lowered, it would leave the import unused at its level, which `swiftc` warns about.
public import Foundation

public func stamped() -> Date {
    Date()
}
