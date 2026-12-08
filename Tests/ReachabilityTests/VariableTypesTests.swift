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
            ("s:14PrefsKitClient1SV1b0aB05OuterV0bA0E5AddedVySi_Gvp", [["KitPrefs", "PrefsKit"], ["Swift"]]),
            // Wide.Wide.wide : (Many.KindAa, …, Many.KindPp, Many.KindPp)?, the last a 36th node repeated
            (
                "s:4WideAAV4wide4Many6KindAaV_AD0D2BbVAD0D2CcVAD0D2DdVAD0D2EeVAD0D2FfVAD0D2GgVAD0D2HhVAD0D2IiV"
                    + "AD0D2JjVAD0D2KkVAD0D2LlVAD0D2MmVAD0D2NnVAD0D2OoVAD0D2PpVA8_tSgvp",
                [["Many"], ["Swift"]]
            ),
        ])
    func readsTheModulesOfEachNominalType(usr: String, modules: [[String]]) {
        let read = VariableTypes.declaringModules(ofVariable: usr)
        #expect(read.map { Set($0) } == Set(modules.map(Set.init)))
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
        ])
    func readsNoTypeOfAnotherSymbolOrOfANameItDoesNotRead(usr: String) {
        #expect(VariableTypes.declaringModules(ofVariable: usr) == nil)
    }
}
