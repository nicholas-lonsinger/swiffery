// With `MemberImportVisibility`, the cross-import overlay's member is visible here through what the file's imports
// load, though `Direct.swift` loads the overlay into the module too.
@_implementationOnly import Pair
@_implementationOnly import Partner

// swiffery:ignore - names a member the cross-import overlay declares
func overlay() -> Int {
    1.overlaid
}
