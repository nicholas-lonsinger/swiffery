// Names nothing of its imports' modules, which together load their cross-import overlay for the module's clients, as
// no other file here does, and `OverlayClient` names its member.
import Pair
import Partner

public func exposed() -> Int {
    1
}
