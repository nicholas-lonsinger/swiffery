// Imports nothing that loads the cross-import overlay, which `OverlayDirectReader` loads for its clients: without
// `MemberImportVisibility`, a member is visible wherever its module is loaded.
import OverlayDirectReader

// swiffery:ignore - names a declaration of a first-party module and a member of the cross-import overlay
func client() -> Int {
    exposed() + 1.overlaid
}
