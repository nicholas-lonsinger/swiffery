import Testing

@testable import Reachability

/// USRs `swiftc` 6.4.2 wrote for variables, functions, initializers, subscripts and enum cases, each with the modules
/// of every nominal type in its type and in its conformances as `swift-demangle -tree-only` reads them, its demangled
/// form beside it.
struct DeclarationTypesTests {
    @Test(
        arguments: [
            // C.S.p : A.Prefs
            ("s:1C1SV1p1A5PrefsVvp", [["A"]]),
            // C.S.prefsPrefs : A.Prefs, the type's name a word of the variable's
            ("s:1C1SV10prefsPrefs1A0B0Vvp", [["A"]]),
            // PrefsKitClient.PrefsKitPrefs.prefsKitPrefs : PrefsKit.Prefs, the module's name words of others
            ("s:14PrefsKitClient0abA0V05prefsbA00aB00A0Vvp", [["PrefsKit"]]),
            // C.S.(q in _C997EF6CA0B3A9A320DCEBE314468C93) : (A.Prefs, Swift.Int)
            ("s:1C1SV1q33_C997EF6CA0B3A9A320DCEBE314468C93LL1A5PrefsV_Sitvp", [["A"], ["Swift"]]),
            // C.S.trio : (Swift.Int, Swift.Int, Swift.Int, A.Prefs, A.Prefs, A.Prefs)
            ("s:1C1SV4trioSi_S2i1A5PrefsVA2Gtvp", [["A"], ["Swift"]]),
            // C.S.t : (a: A.Prefs, b: (Swift.Int, [Swift.String : A.Box]))?
            ("s:1C1SV1t1A5PrefsV1a_Si_SDySSAE3BoxCGt1btSgvp", [["A"], ["Swift"]]),
            // C.S.f0 : () -> A.Prefs
            ("s:1C1SV2f01A5PrefsVycvp", [["A"]]),
            // C.S.f2 : (A.Prefs, Swift.Int) async throws -> A.Prefs?
            ("s:1C1SV2f2y1A5PrefsVSgAG_SitYaKcvp", [["A"], ["Swift"]]),
            // C.S.f4 : @Swift.MainActor (A.Prefs...) -> ()
            ("s:1C1SV2f4yy1A5PrefsVd_tScMYccvp", [["A"], ["Swift"]]),
            // PrefsKitClient.S.g : () throws(PrefsKit.PrefsKitError) -> ()
            ("s:14PrefsKitClient1SV1gyy0aB00aB5ErrorOYKcvp", [["PrefsKit"]]),
            // PrefsKitClient.S.l : (inout PrefsKit.Prefs, __owned PrefsKit.Prefs, __shared PrefsKit.Prefs) -> ()
            ("s:14PrefsKitClient1SV1lyy0aB00A0Vz_AGnAGtcvp", [["PrefsKit"]]),
            // C.S.e : A.Proto & Swift.Sendable
            ("s:1C1SV1e1A5Proto_s8Sendablepvp", [["A"], ["Swift"]]),
            // PrefsKitClient.S.c : PrefsKit.Base & PrefsKit.Plain
            ("s:14PrefsKitClient1SV1c0aB05Plain_AE4BaseCXcvp", [["PrefsKit"]]),
            // PrefsKitClient.S.n : any Swift.Sequence<PrefsKit.Prefs>
            ("s:14PrefsKitClient1SV1nST_p0aB00A0V7ElementRts_XPvp", [["PrefsKit"], ["Swift"]]),
            // C.S.em : A.Proto.Type
            ("s:1C1SV2em1A5Proto_pXpvp", [["A"]]),
            // C.S.o : Swift.AnyObject?
            ("s:1C1SV1oyXlSgvp", [["Swift"]]),
            // C.G.x : τ_0_0.Element?
            ("s:1C1GV1x7ElementQzSgvp", [["Swift"]]),
            // PrefsKitClient.S.f : τ_0_0.Pair.Held
            ("s:14PrefsKitClient1SV1f4Pair_4HeldQZvp", []),
            // PrefsKitClient.S.i : some
            ("s:14PrefsKitClient1SV1iQrvp", []),
            // static (extension in C):A.Gen<τ_0_0 where τ_0_0 == Swift.Int>.shared : A.Prefs
            ("s:1A3GenV1CSiRszlE6sharedAA5PrefsVvpZ", [["A"]]),
            // PrefsKitClient.S.b : (extension in KitPrefs):PrefsKit.Outer<Swift.Int>.Added
            (
                "s:14PrefsKitClient1SV1b0aB05OuterV0bA0E5AddedVySi_Gvp",
                [["KitPrefs", "PrefsKit"], ["PrefsKit"], ["Swift"]]
            ),
            // Wide.Wide.wide : (Many.KindAa, …, Many.KindPp, Many.KindPp)?, the last a 36th node repeated
            (
                "s:4WideAAV4wide4Many6KindAaV_AD0D2BbVAD0D2CcVAD0D2DdVAD0D2EeVAD0D2FfVAD0D2GgVAD0D2HhVAD0D2IiV"
                    + "AD0D2JjVAD0D2KkVAD0D2LlVAD0D2MmVAD0D2NnVAD0D2OoVAD0D2PpVA8_tSgvp",
                [["Many"], ["Swift"]]
            ),
            // A.q : Swift.InlineArray<2, Swift.Int>
            ("s:1A1qs11InlineArrayVy$1_SiGvp", [["Swift"]]),
            // C.S.p : (Swift.Int, …), `Swift.Int` repeated 2,048 times after the first, the most `swift-demangle` reads
            ("s:1C1SV1pSi_S2048itvp", [["Swift"]]),
            // A.S.p : (A.Prefs, …), a remembered node repeated 2,048 times after the first
            ("s:1A1SV1pAA5PrefsV_A2048Ftvp", [["A"]]),
            // C.S.p : ([(Swift.Int, …)], [([(Swift.Int, …)], …)]), written by hand: the second element 2,048 times the
            // first, whose tuple is 2,048 `Swift.Int`s
            ("s:1C1SV1pSaySi_S2047itG_SayAE_A2047EtGtvp", [["Swift"]]),
            // C.S.b : P.Box<A.Prefs>, `A.Prefs` conforming to `P.Tagged` as `D` declares
            ("s:1C1SV1b1P3BoxVy1A5PrefsVAjE6Tagged1DyHCg_Gvp", [["A"], ["P"]]),
            // C.take(P.Box<A.Prefs>) -> ()
            ("s:1C4takeyy1P3BoxVy1A5PrefsVAhC6Tagged1DyHCg_GF", [["A"], ["P"]]),
            // C.take(Swift.Set<A.Prefs>, Swift.Dictionary<A.Prefs, P.Box<A.Prefs>>) -> ()
            (
                "s:1C4takeyyShy1A5PrefsVAESH1DyHCg_G_SDyAE1P3BoxVyA2eH6TaggedAFyHCg_GAESHAFyHCg_GtF",
                [["A"], ["P"], ["Swift"]]
            ),
            // C.conditional(P.Box<A.Prefs?>) -> (), `D2` declaring `Optional`'s conformance where `Wrapped` conforms
            ("s:1C11conditionalyy1P3BoxVy1A5PrefsVSgAiC6Tagged2D2AhcJ1DyHC_HCg_GF", [["A"], ["P"], ["Swift"]]),
            // C.dependent<A where A: P.Tagged>(P.Box<A?>) -> ()
            ("s:1C9dependentyy1P3BoxVyxSgAfC6Tagged2D2xAcGHD1__HCg_GAcGRzlF", [["P"], ["Swift"]]),
            // C.nonRetroactiveRoot(P2.Box2<[A.Prefs]>) -> (), `P2` declaring `Array`'s conformance
            (
                "s:1C18nonRetroactiveRootyy2P24Box2VySay1A5PrefsVGAiC7Tagged2HpAhcJ2D3yHC_HCg_GF",
                [["A"], ["P2"], ["Swift"]]
            ),
            // C.elements<A where A: Swift.Sequence, A.Element == P.Box<A.Prefs>>(A) -> ()
            ("s:1C8elementsyyxSTRz1P3BoxVy1A5PrefsVAhC6Tagged1DyHCg_G7ElementRtzlF", [["A"], ["P"], ["Swift"]]),
            // static C.S.st(P.Box<A.Prefs>) throws -> Swift.Int
            ("s:1C1SV2stySi1P3BoxVy1A5PrefsVAjE6Tagged1DyHCg_GKFZ", [["A"], ["P"], ["Swift"]]),
            // C.S.gen<A where A: P.Tagged, A: Swift.Hashable>(_: A, b: P.Box<A.Prefs>) async -> A
            ("s:1C1SV3gen_1bxx_1P3BoxVy1A5PrefsVAkF6Tagged1DyHCg_GtYaAfLRzSHRzlF", [["A"], ["P"], ["Swift"]]),
            // static C.S.== infix(C.S, P.Box<A.Prefs>) -> Swift.Bool
            ("s:1C1SV2eeoiySbAC_1P3BoxVy1A5PrefsVAjE6Tagged1DyHCg_GtFZ", [["A"], ["C"], ["P"], ["Swift"]]),
            // static C.S.- prefix(C.S) -> P.Box<A.Prefs>
            ("s:1C1SV1sopy1P3BoxVy1A5PrefsVAjE6Tagged1DyHCg_GACFZ", [["A"], ["C"], ["P"]]),
            // C.S.init(P.Box<A.Prefs>) -> C.S
            ("s:1C1SVyAC1P3BoxVy1A5PrefsVAiD6Tagged1DyHCg_Gcfc", [["A"], ["C"], ["P"]]),
            // C.S.(in _F0FAAAFF1C3E95CEF0422325B0F9BB71).init(_: P.Box<A.Prefs>, flag: Swift.Bool) -> C.S
            (
                "s:1C1SV_4flagAC1P3BoxVy1A5PrefsVAjE6Tagged1DyHCg_G_Sbtc33_F0FAAAFF1C3E95CEF0422325B0F9BB71Llfc",
                [["A"], ["C"], ["P"], ["Swift"]]
            ),
            // C.K.init(P.Box<A.Prefs>) -> C.K
            ("s:1C1KCyAC1P3BoxVy1A5PrefsVAiD6Tagged1DyHCg_Gcfc", [["A"], ["C"], ["P"]]),
            // C.K.deinit
            ("s:1C1KCfd", []),
            // C.K.subscript(Swift.Int) -> A.Prefs
            ("s:1C1KVy1A5PrefsVSicip", [["A"], ["Swift"]]),
            // C.S.subscript(key: Swift.Int) -> P.Box<A.Prefs>
            ("s:1C1SV3key1P3BoxVy1A5PrefsVAjE6Tagged1DyHCg_GSi_tcip", [["A"], ["P"], ["Swift"]]),
            // C.E.x(C.E.Type) -> (P.Box<A.Prefs>) -> C.E
            ("s:1C1EO1xyAC1P3BoxVy1A5PrefsVAjE6Tagged1DyHCg_GcACmF", [["A"], ["C"], ["P"]]),
            // (extension in C):P.Box< where A == A.Prefs>.ext() -> ()
            ("s:1P3BoxV1C1A5PrefsVRszrlE3extyyF", []),
            // C.S.café : A.Prefs, its name in Punycode
            ("s:1C1SV007caf_dma1A5PrefsVvp", [["A"]]),
        ])
    func readsTheModulesOfEachNominalType(usr: String, modules: [[String]]) {
        let read = DeclarationTypes.declarationType(usr)
        #expect(read.map { Set($0.types.union($0.conformingTypes).map(\.modules)) } == Set(modules.map(Set.init)))
    }

    /// USRs whose conformances name a type their type does not, each with the names of the types of the conformances,
    /// as `swift-demangle -tree-only` reads them.
    @Test(
        arguments: [
            // C.take(P.Box<A.Wrapper<A.Outer>>) -> (), `D` declaring `Wrapper`'s conformance where `T.Inner`
            // conforms, and `D2` that of `A.Outer.Inner`, `A.Prefs`
            (
                "s:1C4takeyy1P3BoxVy1A7WrapperVyAF5OuterVGAkC6Tagged1DAjF8HasInnerHPyHC_AF5PrefsVAcL2D2yHCHCg_GF",
                ["Outer", "Prefs", "Wrapper"]
            ),
            // C.open(P.HBox<A.Outer>) -> (), `D2` declaring the conformance of `A.Outer.Inner`, `A.Prefs`
            ("s:1C4openyy1P4HBoxVy1A5OuterVAF5PrefsVAC6Tagged2D2yHCg0_GF", ["Prefs"]),
            // C.sub(P.Box<A.Sub>) -> (), `D` declaring the conformance `A.Sub` inherits from its superclass
            ("s:1C3subyy1P3BoxVy1A3SubCAhC6Tagged1DyHCg_GF", ["Sub"]),
        ])
    func readsTheTypesOfTheConformancesItSpells(usr: String, types: [String]) throws {
        let read = try #require(DeclarationTypes.declarationType(usr))
        #expect(Set(read.conformingTypes.map(\.name)) == Set(types))
    }

    @Test func readsAClassAsOne() throws {
        // C.sub(P.Box<A.Sub>) -> ()
        let read = try #require(DeclarationTypes.declarationType("s:1C3subyy1P3BoxVy1A3SubCAhC6Tagged1DyHCg_GF"))
        #expect(read.classes == [NominalType(name: "Sub", modules: ["A"])])
    }

    @Test func readsWhatADeclarationIsDeclaredIn() throws {
        // static (extension in C):A.Gen<τ_0_0 where τ_0_0 == Swift.Int>.shared : A.Prefs
        let read = try #require(DeclarationTypes.declarationType("s:1A3GenV1CSiRszlE6sharedAA5PrefsVvpZ"))
        #expect(read.context == [NominalType(name: "Gen", modules: ["A"]), NominalType(name: "Si", modules: ["Swift"])])
        #expect(read.types == [NominalType(name: "Prefs", modules: ["A"])])
    }

    /// USRs with the names of the generic types their type binds, and of those the requirements of the extension they
    /// are members of bind.
    @Test(
        arguments: [
            // C.S.p : A.Prefs
            ("s:1C1SV1p1A5PrefsVvp", [], []),
            // C.S.j : P.Joined<A.Shelf>?
            ("s:1C1SV1j1P6JoinedVy1A5ShelfVGSgvp", ["Joined", "Sq"], []),
            // C.S.t : (a: A.Prefs, b: (Swift.Int, [Swift.String : A.Box]))?
            ("s:1C1SV1t1A5PrefsV1a_Si_SDySSAE3BoxCGt1btSgvp", ["SD", "Sq"], []),
            // C.S.i : A.Outer<Swift.Int>.Inner
            ("s:1C1SV1i1A5OuterV5InnerVySi_Gvp", ["Inner", "Outer"], []),
            // C.elements<A where A: Swift.Sequence, A.Element == P.Box<A.Prefs>>(A) -> ()
            ("s:1C8elementsyyxSTRz1P3BoxVy1A5PrefsVAhC6Tagged1DyHCg_G7ElementRtzlF", ["Box"], []),
            // (extension in C):P.Plain<A where A == P.Joined<A.Shelf>>.g() -> ()
            ("s:1P5PlainV1CAA6JoinedVy1A5ShelfVGRszlE1gyyF", [], ["Joined"]),
        ])
    func readsTheGenericTypesItBinds(usr: String, bound: [String], contextBound: [String]) throws {
        let read = try #require(DeclarationTypes.declarationType(usr))
        #expect(Set(read.boundGenerics.map(\.name)) == Set(bound))
        #expect(Set(read.contextBoundGenerics.map(\.name)) == Set(contextBound))
    }

    @Test(
        arguments: [
            // C.first<A where A: Swift.Sequence>(of: A) -> A.Element?
            ("s:1C5first2of7ElementQzSgx_tSTRzlF", true, false),
            // C.Labeling.label() -> A.Label
            ("s:1C8LabelingP5label5LabelQzyF", true, true),
            // C.sub(P.Box<A.Sub>) -> ()
            ("s:1C3subyy1P3BoxVy1A3SubCAhC6Tagged1DyHCg_GF", false, false),
        ])
    func readsWhetherItNamesAnAssociatedTypeAndIsARequirement(
        usr: String, namesAssociatedType: Bool, isRequirement: Bool
    ) throws {
        let read = try #require(DeclarationTypes.declarationType(usr))
        #expect(read.namesAssociatedType == namesAssociatedType)
        #expect(read.isRequirement == isRequirement)
    }

    @Test(
        arguments: [
            // C.S.p.getter : A.Prefs
            "s:1C1SV1p1A5PrefsVvg",
            // C.S.subscript.getter : (P.Box<A.Prefs>) -> Swift.Int
            "s:1C1SVySi1P3BoxVy1A5PrefsVAiD6Tagged1DyHCg_Gcig",
            // box #1 : P.Box<A.Prefs> in C.take(P.Box<A.Prefs>) -> (), a parameter
            "s:1C4takeyy1P3BoxVy1A5PrefsVAhC6Tagged1DyHCg_GF3boxL_AKvp",
            // C.S, a type
            "s:1C1SV",
            // An `@objc` property's
            "c:@M@C@objc(cs)K(py)name",
            // `Swift.Int` repeated 2,049 times after the first, which `swift-demangle` does not read
            "s:1C1SV1pSi_S2049itvp",
            // A remembered node repeated 2,049 times after the first
            "s:1A1SV1pAA5PrefsV_A2049Ftvp",
        ])
    func readsNoTypeOfAnotherSymbolOrOfANameItDoesNotRead(usr: String) {
        #expect(DeclarationTypes.declarationType(usr) == nil)
    }

    /// The USR and the name of a type and the USR of a variable of a type naming it, as the index store holds them.
    @Test(
        arguments: [
            // A.Prefs; C.S.p : A.Prefs
            ("s:1A5PrefsV", "Prefs", "s:1C1SV1p1A5PrefsVvp"),
            // Swift.Int; C.S.n : Swift.Int
            ("s:Si", "Int", "s:1C1SV1nSivp"),
            // A.Outer.Inner; C.S.i : A.Outer<Swift.Int>.Inner
            ("s:1A5OuterV5InnerV", "Inner", "s:1C1SV1i1A5OuterV5InnerVySi_Gvp"),
            // A.Outer; C.S.i : A.Outer<Swift.Int>.Inner
            ("s:1A5OuterV", "Outer", "s:1C1SV1i1A5OuterV5InnerVySi_Gvp"),
            // (extension in K):A.Outer.Added; C.S.a : (extension in K):A.Outer<Swift.Int>.Added
            ("s:1A5OuterV1KE5AddedV", "Added", "s:1C1SV1a1A5OuterV1KE5AddedVySi_Gvp"),
            // A.Plotted; C.S.e : any A.Plotted
            ("s:1A7PlottedP", "Plotted", "s:1C1SV1e1A7Plotted_pvp"),
            // NSCopying; O.S.a : any NSCopying & NSSecureCoding & NSObjectProtocol
            ("c:objc(pl)NSCopying", "NSCopying", "s:1O1SV1aSo9NSCopying_So14NSSecureCodingSo8NSObjectpvp"),
            // NSNotificationCenter; O.S.c : NotificationCenter
            ("c:objc(cs)NSNotificationCenter", "NotificationCenter", "s:1O1SV1cSo20NSNotificationCenterCvp"),
            // CGPoint; C.S.point : CGPoint
            ("c:@S@CGPoint", "CGPoint", "s:1C1SV5pointSo7CGPointVvp"),
            // A.Café; C.S.cafe : A.Café, its name in Punycode
            ("s:1A007Caf_dmaV", "Café", "s:1C1SV4cafe1A007Caf_dmaVvp"),
            // A.Kept, declared in Swift, whose `@objc` attribute names it `K`; C.S.kept : A.Kept
            ("c:@M@A@objc(cs)K", "Kept", "s:1C1SV4kept1A4KeptCvp"),
        ])
    func namesATypeAsTheTypeOfAVariableNamesIt(type: String, name: String, variable: String) throws {
        let named = try #require(DeclarationTypes.nominalType(usr: type, name: name))
        #expect(DeclarationTypes.declarationType(variable)?.types.contains(named) == true)
        // C.S.o : Swift.AnyObject?
        #expect(DeclarationTypes.declarationType("s:1C1SV1oyXlSgvp")?.types.contains(named) == false)
    }

    @Test(
        arguments: [
            // C.S.p : A.Prefs
            "s:1C1SV1p1A5PrefsVvp",
            // An `@objc` property's
            "c:objc(cs)K(py)name",
            // A C struct nested in another
            "c:@S@Outer@S@Inner",
        ])
    func readsNoNominalTypeOfAnotherSymbol(usr: String) {
        #expect(DeclarationTypes.nominalType(usr: usr, name: "name") == nil)
    }

    @Test(
        arguments: [
            // A.Items.Element, a typealias the compiler inferred as a type witness
            ("s:1A5ItemsV7Elementa", true),
            // Swift.Float64
            ("s:s7Float64a", false),
        ])
    func tellsATypeMember(usr: String, isMember: Bool) {
        #expect(DeclarationTypes.isTypeMember(usr) == isMember)
    }
}
