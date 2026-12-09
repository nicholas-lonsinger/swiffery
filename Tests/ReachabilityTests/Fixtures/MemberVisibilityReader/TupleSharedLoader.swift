// This import and `NotNominalDynamicWrapped.swift`'s are the module's only imports of `AlmanacConformances`, and each
// file names a member the store records nothing at. The imports the report lists are deleted together, which would
// unload the module, so neither is listed, though deleting either alone would unload nothing.
import AlmanacConformances

// swiffery:ignore - names a tuple's element
func sharedLoaderCounts() -> [Int] {
    [(name: "a", count: 1)].map { $0.count }
}
