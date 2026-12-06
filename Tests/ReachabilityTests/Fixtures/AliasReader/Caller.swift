import Catalog

// swiffery:ignore - names a member of a module another file of the module loads
func aliasedCall() -> String {
    makeBook().summary()
}
