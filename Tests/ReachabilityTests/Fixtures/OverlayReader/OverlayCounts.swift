// The file names a tuple's element, which the store records nothing at, and a member the cross-import overlay declares,
// which one of its imports brings without the store showing which: a use the store records needs one of them, so
// neither is undecided.
import Pair
import Partner

// swiffery:ignore - names a member the cross-import overlay declares and a tuple's element
func overlaidCounts() -> [Int] {
    [(name: "a", count: 1.overlaid)].map { $0.count }
}
