#if !CONFIGURED_A
import Catalog

// swiffery:ignore - names a member of a module another file of the compilation loads
func callWithoutA() -> String {
    makeBook().summary()
}
#endif
