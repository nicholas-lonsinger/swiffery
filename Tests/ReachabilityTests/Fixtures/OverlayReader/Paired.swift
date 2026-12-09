// Names nothing of its imports' modules, which together load their cross-import overlay `_Pair_Partner`, as only
// `PairUser.swift` does besides: deleting one import of each file unloads it, and `Overlaid.swift` names its member.
import Pair
import Partner

// swiffery:ignore - names nothing of a first-party module
func paired() -> Int {
    1
}
