// `Pair` declares `_Pair_Partner` its cross-import overlay with `Partner`: a file importing both sees its declarations.
@_implementationOnly import Pair
@_implementationOnly import Partner

// swiffery:ignore - names a declaration of the cross-import overlay only
func directOverlay() -> Int {
    overlayValue
}
