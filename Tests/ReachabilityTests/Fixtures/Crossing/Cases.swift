// Enumeration cases the compiler names for a type only the right build's tool uses, one of them compiled only by the
// left build.

// A case is needed to compile an enumeration with a raw type, which does not compile without one.
public enum Coded: Int { // expect left: unused enum 'Coded'
    #if LEFT
    case leftCode
    #else
    case rightCode
    #endif
}

// `allCases` is written of the cases there are: the left build's can go, as the left build never iterates them.
public enum Iterated: CaseIterable { // expect left: unused enum 'Iterated'
    case shared
    #if LEFT
    case leftCase // expect combined: unused enum case 'leftCase'
    #endif
}
