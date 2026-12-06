// Only a source under a build directory calls this.
func calledOnlyByGeneratedSource() -> Int {
    1
}

// Only an enumeration case in a source under a build directory names this, in a reference the store attributes to no
// declaration.
public struct NamedOnlyByAGeneratedCase {}
