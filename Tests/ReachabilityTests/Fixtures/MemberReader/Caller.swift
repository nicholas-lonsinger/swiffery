import Catalog

// swiffery:ignore - names a member of a module another file of the module loads
func caller() -> String {
    makeBook().summary()
}
