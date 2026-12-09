// `@_implementationOnly`, as each import here but those of `Exposed.swift`: the module loads the cross-import overlay
// without loading it for its clients.
@_implementationOnly import _Pair_Partner

// swiffery:ignore - names a declaration of the overlay it imports
func direct() -> Int {
    overlayValue
}
