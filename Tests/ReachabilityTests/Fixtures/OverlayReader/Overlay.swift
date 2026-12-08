// `Pair` declares `PairOverlay` its cross-import overlay with `Partner`, which only a file importing both loads.
import Pair
import Partner

// swiffery:ignore - names a member the cross-import overlay declares
func overlay() -> Int {
    1.overlaid // expect: unjudged 'overlaid' of 'PairOverlay', until the file imports 'PairOverlay'
}
