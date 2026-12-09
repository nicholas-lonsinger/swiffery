// `Pair` declares `PairOverlay` its cross-import overlay with `Partner`, which only a file importing both loads.
import Pair // expect: undecided-import import of 'Pair'
import Partner // expect: undecided-import import of 'Partner'

// swiffery:ignore - names a member the cross-import overlay declares
func overlay() -> Int {
    1.overlaid
}
