// Imports nothing: without `MemberImportVisibility`, a member is visible wherever its module is loaded.

// swiffery:ignore - names a member of the cross-import overlay `Paired.swift` and `PairUser.swift` load
func overlaid() -> Int {
    1.overlaid
}
