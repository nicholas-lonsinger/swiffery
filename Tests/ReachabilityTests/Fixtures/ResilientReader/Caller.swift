import Catalog
import Resilient

// swiffery:ignore - names a member of a module another file of the module loads
func resilientCall() -> String {
    makeBook().summary() + resilientSummary()
}
