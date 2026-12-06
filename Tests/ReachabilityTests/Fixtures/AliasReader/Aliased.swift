// Built with `-module-alias Reader=Partner`: the import loads `Partner`, which loads nothing else for its clients.
import Reader

// swiffery:ignore - names a declaration of the module the import's alias names
func aliased() -> Int {
    partnerValue
}
