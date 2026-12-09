// The file names a tuple's element, which the store records nothing at, and a member the cross-import overlay declares,
// a module none of its imports names: the store does not show which imports load it, so the scan cannot tell whether
// deleting them would stop it being loaded, and neither is undecided.
import Pair
import Partner

// swiffery:ignore - names a member the cross-import overlay declares and a tuple's element
func overlaidCounts() -> [Int] {
    [(name: "a", count: 1.overlaid)].map { $0.count }
}
