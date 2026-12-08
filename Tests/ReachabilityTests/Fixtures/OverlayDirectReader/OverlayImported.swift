// `Overlay` with the cross-import overlay imported.
import Pair // expect: unused-import import of 'Pair'
import PairOverlay
import Partner // expect: unused-import import of 'Partner'

// swiffery:ignore - names a declaration of the overlay it imports
private func directOverlay() -> Int {
    overlayValue
}
