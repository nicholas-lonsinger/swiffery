// `Pair` declares `PairOverlay` its cross-import overlay with `Partner`: a file importing both sees its declarations.
import Pair // expect: undecided-import import of 'Pair'
import Partner // expect: undecided-import import of 'Partner'

// swiffery:ignore - names a declaration of the cross-import overlay only
func directOverlay() -> Int {
    overlayValue
}
