// The file names a tuple's element, which the store records nothing at, and a member of the cross-import overlay, which
// `MemberImportVisibility` makes visible here only through what the file's imports load: the store does not show
// which of them load it, and neither is undecided.
@_implementationOnly import Pair
@_implementationOnly import Partner

// swiffery:ignore - names a member the cross-import overlay declares and a tuple's element
func overlaidCounts() -> [Int] {
    [(name: "a", count: 1.overlaid)].map { $0.count }
}
