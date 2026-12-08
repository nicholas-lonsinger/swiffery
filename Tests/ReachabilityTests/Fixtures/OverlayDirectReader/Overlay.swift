// `Pair` declares `PairOverlay` its cross-import overlay with `Partner`: a file importing both sees its declarations.
import Pair
import Partner

// swiffery:ignore - names a declaration of the cross-import overlay only
private func directOverlay() -> Int {
    overlayValue // expect: unjudged 'overlayValue' of 'PairOverlay', until the file imports 'PairOverlay'
}
