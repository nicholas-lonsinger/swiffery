import Foundation
import ResourceReferences
import Testing

struct PropertyListTests {
    @Test func everyClassNamingKeyIsReadWhereInfoPlistHoldsIt() throws {
        let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>NSPrincipalClass</key>
                <string>FixtureApplication</string>
                <key>NSPrincipalClass-macos~mac</key>
                <string>$(PRODUCT_MODULE_NAME).MacApplication</string>
                <key>CLKComplicationPrincipalClass</key>
                <string>Watch.ComplicationSource</string>
                <key>WKExtensionDelegateClassName</key>
                <string>$(PRODUCT_NAME).ExtensionDelegate</string>
                <key>InputMethodServerControllerClass</key>
                <string>FixtureInputController</string>
                <key>InputMethodServerDelegateClass</key>
                <string>FixtureInputDelegate</string>
                <key>InputMethodServerPreferencesWindowControllerClass</key>
                <string>FixturePreferencesController</string>
                <key>NSExtension</key>
                <dict>
                    <key>NSExtensionPrincipalClass</key>
                    <string>${PRODUCT_MODULE_NAME}.ShareController</string>
                    <key>ProExtensionPrincipalClass</key>
                    <string>CompressorExtension</string>
                    <key>ProExtensionPrincipalViewControllerClass</key>
                    <string>WorkflowViewController</string>
                    <key>NSPrincipalClass</key>
                    <string>NestedDecoy</string>
                    <key>NSExtensionAttributes</key>
                    <dict>
                        <key>XCSourceEditorExtensionPrincipalClass</key>
                        <string>EditorExtension</string>
                        <key>XCSourceEditorCommandDefinitions</key>
                        <array>
                            <dict>
                                <key>XCSourceEditorCommandClassName</key>
                                <string>SortCommand</string>
                                <key>XCSourceEditorCommandName</key>
                                <string>CommandNameDecoy</string>
                            </dict>
                        </array>
                        <key>XCSourceEditorCommandClassName</key>
                        <string>MisplacedCommandDecoy</string>
                    </dict>
                </dict>
                <key>EXAppExtensionAttributes</key>
                <dict>
                    <key>EXPrincipalClass</key>
                    <string>DownloaderExtension</string>
                </dict>
                <key>NetworkExtension</key>
                <dict>
                    <key>NEProviderClasses</key>
                    <dict>
                        <key>com.apple.networkextension.filter-data</key>
                        <string>$(PRODUCT_MODULE_NAME).FilterDataProvider</string>
                        <key>com.apple.networkextension.app-proxy</key>
                        <string>AppProxyProvider</string>
                    </dict>
                </dict>
                <key>UIApplicationSceneManifest</key>
                <dict>
                    <key>UISceneConfigurations</key>
                    <dict>
                        <key>UIWindowSceneSessionRoleApplication</key>
                        <array>
                            <dict>
                                <key>UISceneDelegateClassName</key>
                                <string>SceneDelegate</string>
                                <key>UISceneClassName</key>
                                <string>UIWindowScene</string>
                            </dict>
                        </array>
                        <key>CPTemplateApplicationSceneSessionRoleApplication</key>
                        <array>
                            <dict>
                                <key>UISceneDelegateClassName</key>
                                <string>CarPlaySceneDelegate</string>
                            </dict>
                        </array>
                    </dict>
                </dict>
                <key>CFBundleDocumentTypes</key>
                <array>
                    <dict>
                        <key>NSDocumentClass</key>
                        <string>FixtureDocument</string>
                        <key>UIDocumentClass</key>
                        <string>MobileDocument</string>
                        <key>CFBundleTypeName</key>
                        <string>DocumentTypeDecoy</string>
                    </dict>
                    <dict>
                        <key>NSDocumentClass</key>
                        <string></string>
                    </dict>
                </array>
                <key>NSExtensionPrincipalClass</key>
                <string>TopLevelDecoy</string>
                <key>NSPrincipalClass~ipadx</key>
                <string>QualifierDecoy</string>
                <key>LSUIElement</key>
                <true/>
            </dict>
            </plist>
            """
        let references = try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8))
        #expect(
            references == [
                ClassReference(
                    name: .runtime("FixtureApplication"), line: 6, origin: .propertyList(["NSPrincipalClass"])),
                ClassReference(
                    name: .qualified(module: .product, name: "MacApplication"), line: 8,
                    origin: .propertyList(["NSPrincipalClass"])),
                ClassReference(
                    name: .qualified(module: .named("Watch"), name: "ComplicationSource"), line: 10,
                    origin: .propertyList(["CLKComplicationPrincipalClass"])),
                ClassReference(
                    name: .unresolved("$(PRODUCT_NAME).ExtensionDelegate"), line: 12,
                    origin: .propertyList(["WKExtensionDelegateClassName"])),
                ClassReference(
                    name: .runtime("FixtureInputController"), line: 14,
                    origin: .propertyList(["InputMethodServerControllerClass"])),
                ClassReference(
                    name: .runtime("FixtureInputDelegate"), line: 16,
                    origin: .propertyList(["InputMethodServerDelegateClass"])),
                ClassReference(
                    name: .runtime("FixturePreferencesController"), line: 18,
                    origin: .propertyList(["InputMethodServerPreferencesWindowControllerClass"])),
                ClassReference(
                    name: .qualified(module: .product, name: "ShareController"), line: 22,
                    origin: .propertyList(["NSExtension", "NSExtensionPrincipalClass"])),
                ClassReference(
                    name: .runtime("CompressorExtension"), line: 24,
                    origin: .propertyList(["NSExtension", "ProExtensionPrincipalClass"])),
                ClassReference(
                    name: .runtime("WorkflowViewController"), line: 26,
                    origin: .propertyList(["NSExtension", "ProExtensionPrincipalViewControllerClass"])),
                ClassReference(
                    name: .runtime("EditorExtension"), line: 32,
                    origin: .propertyList([
                        "NSExtension", "NSExtensionAttributes", "XCSourceEditorExtensionPrincipalClass",
                    ])),
                ClassReference(
                    name: .runtime("SortCommand"), line: 37,
                    origin: .propertyList([
                        "NSExtension", "NSExtensionAttributes", "XCSourceEditorCommandDefinitions", .anyElement,
                        "XCSourceEditorCommandClassName",
                    ])),
                ClassReference(
                    name: .runtime("DownloaderExtension"), line: 49,
                    origin: .propertyList(["EXAppExtensionAttributes", "EXPrincipalClass"])),
                ClassReference(
                    name: .qualified(module: .product, name: "FilterDataProvider"), line: 56,
                    origin: .propertyList(["NetworkExtension", "NEProviderClasses", .anyValue])),
                ClassReference(
                    name: .runtime("AppProxyProvider"), line: 58,
                    origin: .propertyList(["NetworkExtension", "NEProviderClasses", .anyValue])),
                ClassReference(
                    name: .runtime("SceneDelegate"), line: 69,
                    origin: .propertyList([
                        "UIApplicationSceneManifest", "UISceneConfigurations", .anyValue, .anyElement, "UISceneDelegateClassName",
                    ])),
                ClassReference(
                    name: .runtime("UIWindowScene"), line: 71,
                    origin: .propertyList([
                        "UIApplicationSceneManifest", "UISceneConfigurations", .anyValue, .anyElement, "UISceneClassName",
                    ])),
                ClassReference(
                    name: .runtime("CarPlaySceneDelegate"), line: 78,
                    origin: .propertyList([
                        "UIApplicationSceneManifest", "UISceneConfigurations", .anyValue, .anyElement, "UISceneDelegateClassName",
                    ])),
                ClassReference(
                    name: .runtime("FixtureDocument"), line: 87,
                    origin: .propertyList(["CFBundleDocumentTypes", .anyElement, "NSDocumentClass"])),
                ClassReference(
                    name: .runtime("MobileDocument"), line: 89,
                    origin: .propertyList(["CFBundleDocumentTypes", .anyElement, "UIDocumentClass"])),
            ])
        #expect(Set(references.map(\.origin)) == Set(InfoPlistKey.classNaming.map { .propertyList($0) }))
    }

    @Test func aStringJoinsItsTextAndCDATA() throws {
        let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
                <key>NSPrincipalClass</key>
                <string>Fixture<![CDATA[Appli]]>cation</string>
            </dict>
            </plist>
            """
        #expect(
            try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8)) == [
                ClassReference(name: .runtime("FixtureApplication"), line: 5, origin: .propertyList(["NSPrincipalClass"]))
            ])
    }

    @Test func aPropertyListWhoseRootIsNoDictionaryNamesNoClass() throws {
        let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <array>
                <string>NSPrincipalClass</string>
            </array>
            </plist>
            """
        #expect(try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8)) == [])
    }

    @Test(arguments: [
        ("<key>NSPrincipalClass</key>\n<integer>1</integer>", 5),
        ("<key>NSExtension</key>\n<string>FixtureExtension</string>", 5),
        ("<key>CFBundleDocumentTypes</key>\n<array>\n<string>FixtureDocument</string>\n</array>", 6),
        ("<key>NetworkExtension</key>\n<dict>\n<key>NEProviderClasses</key>\n<array/>\n</dict>", 7),
    ])
    func aClassNamingKeyHoldingTheWrongTypeIsAnError(entry: String, line: Int) {
        let plist =
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\">\n<dict>\n\(entry)\n</dict>\n</plist>"
        #expect {
            try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8))
        } throws: { ($0 as? ResourceError)?.line == line }
    }

    @Test(arguments: [
        // Cut off inside the value.
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\">\n<dict>\n<key>NSPrincipalClass</key>\n<string>Fixture",
        // A key without its value.
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\">\n<dict>\n<key>NSPrincipalClass</key>\n</dict>\n</plist>",
        // No root <plist>.
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<array>\n<string>NSPrincipalClass</string>\n</array>",
    ])
    func aMalformedXMLPropertyListIsAnError(plist: String) {
        #expect(throws: ResourceError.self) { try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8)) }
    }

    @Test func malformedXMLIsAnErrorOnItsLine() {
        let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
                <key>NSPrincipalClass</string>
            </dict>
            </plist>

            """
        #expect {
            try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8))
        } throws: { ($0 as? ResourceError)?.line == 4 }
    }

    @Test func aBinaryPropertyListIsReadWithoutLines() throws {
        let plist = try PropertyListSerialization.data(
            fromPropertyList: [
                "NSPrincipalClass": "BinaryApplication",
                "NSExtension": ["NSExtensionPrincipalClass": "Module.BinaryExtension"],
            ],
            format: .binary, options: 0)
        #expect(
            try ResourceFormat.propertyList.classReferences(in: plist) == [
                ClassReference(
                    name: .runtime("BinaryApplication"), line: nil, origin: .propertyList(["NSPrincipalClass"])),
                ClassReference(
                    name: .qualified(module: .named("Module"), name: "BinaryExtension"), line: nil,
                    origin: .propertyList(["NSExtension", "NSExtensionPrincipalClass"])),
            ])
        #expect(throws: ResourceError.self) { try ResourceFormat.propertyList.classReferences(in: plist.dropLast(8)) }
    }

    @Test func aBinaryValueOfTheWrongTypeIsNamedByItsPath() throws {
        let plist = try PropertyListSerialization.data(
            fromPropertyList: ["NSExtension": true], format: .binary, options: 0)
        #expect {
            try ResourceFormat.propertyList.classReferences(in: plist)
        } throws: { ($0 as? ResourceError)?.description == "NSExtension is not a dictionary" }
    }

    @Test func anOldStylePropertyListIsReadWithLines() throws {
        let plist =
            "{\r    NSPrincipalClass = OldStyleApplication;\r\n"
            + "    NSExtension = { NSExtensionPrincipalClass = \"App.OldStyleExtension\"; };\n"
            + "    // A comment.\r"
            + "    CFBundleDocumentTypes = ({ NSDocumentClass = '\\101ctive\\UD83D\\UDE00Document'; }, );\n"
            + "}"
        #expect(
            try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8)) == [
                ClassReference(
                    name: .runtime("OldStyleApplication"), line: 2, origin: .propertyList(["NSPrincipalClass"])),
                ClassReference(
                    name: .qualified(module: .named("App"), name: "OldStyleExtension"), line: 3,
                    origin: .propertyList(["NSExtension", "NSExtensionPrincipalClass"])),
                ClassReference(
                    name: .runtime("Active😀Document"), line: 5,
                    origin: .propertyList(["CFBundleDocumentTypes", .anyElement, "NSDocumentClass"])),
            ])
    }

    @Test(arguments: [
        ("{\n    NSPrincipalClass = Fixture\n}", 3),
        ("{\n    NSPrincipalClass = Fixture;\n", 3),
        ("{\n    NSPrincipalClass = (Fixture;\n}", 2),
        ("{ NSPrincipalClass = Fixture; }\nFixture", 2),
    ])
    func aMalformedOldStylePropertyListIsAnErrorOnItsLine(plist: String, line: Int) {
        #expect {
            try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8))
        } throws: { ($0 as? ResourceError)?.line == line }
    }
}
