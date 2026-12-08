import LiteralDefaults
import LiteralStage

// The literal takes its type from the module the file imports, which `LiteralStage` loads too.
let half = 1
let typed: Double = half
print(stageVersion, typed / 2)
