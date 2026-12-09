// Names a declaration of `Pair` and nothing of `Partner`, whose import, with that of `Pair`, loads their cross-import
// overlay.
import Pair
import Partner

// swiffery:ignore - names a declaration of a first-party module
func pairUse() -> Int {
    pairValue
}
