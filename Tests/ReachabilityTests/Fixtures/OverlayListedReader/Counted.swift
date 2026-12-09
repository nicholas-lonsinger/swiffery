// Names a tuple's element, which the store records nothing at, and nothing of its imports' modules, which together
// load their cross-import overlay, as no other file here does: deleting either import unloads it, and `Overlaid.swift`
// names its member.
import Pair
import Partner

// swiffery:ignore - names a tuple's element
func counts() -> [Int] {
    [(name: "a", count: 1)].map { $0.count }
}
