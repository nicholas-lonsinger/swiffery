import Testing

@testable import Reachability

/// USRs `swiftc` 6.4.2 wrote for variables, each with the modules of every nominal type in its type as
/// `swift-demangle -tree-only` reads them, its demangled form beside it.
struct VariableTypesTests {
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
        ])
    func readsTheModulesOfEachNominalType(usr: String, modules: [[String]]) {
        let read = VariableTypes.nominalTypes(ofVariable: usr)
        #expect(read.map { Set($0.map(\.modules)) } == Set(modules.map(Set.init)))
    }

    @Test(
        arguments: [
            // C.S.p.getter : A.Prefs
            "s:1C1SV1p1A5PrefsVvg",
            // C.K.subscript(Swift.Int) -> A.Prefs
            "s:1C1KVy1A5PrefsVSicip",
            // C.S.café : A.Prefs, its name in Punycode
            "s:1C1SV007caf_dma1A5PrefsVvp",
            // An `@objc` property's
            "c:@M@C@objc(cs)K(py)name",
            // `Swift.Int` repeated 2,049 times after the first, which `swift-demangle` does not read
            "s:1C1SV1pSi_S2049itvp",
            // A remembered node repeated 2,049 times after the first
            "s:1A1SV1pAA5PrefsV_A2049Ftvp",
        ])
    func readsNoTypeOfAnotherSymbolOrOfANameItDoesNotRead(usr: String) {
        #expect(VariableTypes.nominalTypes(ofVariable: usr) == nil)
    }

    /// The USR of a type and that of a variable of a type naming it, as the index store holds them.
    @Test(
        arguments: [
            // A.Prefs; C.S.p : A.Prefs
            ("s:1A5PrefsV", "s:1C1SV1p1A5PrefsVvp"),
            // Swift.Int; C.S.n : Swift.Int
            ("s:Si", "s:1C1SV1nSivp"),
            // A.Outer.Inner; C.S.i : A.Outer<Swift.Int>.Inner
            ("s:1A5OuterV5InnerV", "s:1C1SV1i1A5OuterV5InnerVySi_Gvp"),
            // A.Outer; C.S.i : A.Outer<Swift.Int>.Inner
            ("s:1A5OuterV", "s:1C1SV1i1A5OuterV5InnerVySi_Gvp"),
            // (extension in K):A.Outer.Added; C.S.a : (extension in K):A.Outer<Swift.Int>.Added
            ("s:1A5OuterV1KE5AddedV", "s:1C1SV1a1A5OuterV1KE5AddedVySi_Gvp"),
            // A.Plotted; C.S.e : any A.Plotted
            ("s:1A7PlottedP", "s:1C1SV1e1A7Plotted_pvp"),
            // NSCopying; O.S.a : any NSCopying & NSSecureCoding & NSObjectProtocol
            ("c:objc(pl)NSCopying", "s:1O1SV1aSo9NSCopying_So14NSSecureCodingSo8NSObjectpvp"),
            // NSNotificationCenter; O.S.c : NotificationCenter
            ("c:objc(cs)NSNotificationCenter", "s:1O1SV1cSo20NSNotificationCenterCvp"),
        ])
    func namesATypeAsTheTypeOfAVariableNamesIt(type: String, variable: String) throws {
        let named = try #require(VariableTypes.nominalType(type))
        #expect(VariableTypes.nominalTypes(ofVariable: variable)?.contains(named) == true)
        // C.S.o : Swift.AnyObject?
        #expect(VariableTypes.nominalTypes(ofVariable: "s:1C1SV1oyXlSgvp")?.contains(named) == false)
    }

    @Test(
        arguments: [
            // C.S.p : A.Prefs
            "s:1C1SV1p1A5PrefsVvp",
            // A class declared in Swift whose `@objc` attribute names it `K`
            "c:@M@C@objc(cs)K",
            // An `@objc` property's
            "c:objc(cs)K(py)name",
        ])
    func readsNoNominalTypeOfAnotherSymbol(usr: String) {
        #expect(VariableTypes.nominalType(usr) == nil)
    }
}
