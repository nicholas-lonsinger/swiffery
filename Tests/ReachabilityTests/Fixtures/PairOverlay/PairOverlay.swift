@_exported import Pair
import Partner

public let overlayValue = 3

extension Int {
    public var overlaid: Int {
        self + overlayValue
    }
}
