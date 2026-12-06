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
        #expect(
            try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8)) == [
                ClassReference(name: .runtime("FixtureApplication"), line: 6, origin: .propertyList(.principalClass)),
                ClassReference(
                    name: .qualified(module: .product, name: "MacApplication"), line: 8,
                    origin: .propertyList(.principalClass)),
                ClassReference(
                    name: .qualified(module: .named("Watch"), name: "ComplicationSource"), line: 10,
                    origin: .propertyList(.complicationPrincipalClass)),
                ClassReference(
                    name: .unresolved("$(PRODUCT_NAME).ExtensionDelegate"), line: 12,
                    origin: .propertyList(.extensionDelegateClassName)),
                ClassReference(
                    name: .qualified(module: .product, name: "ShareController"), line: 16,
                    origin: .propertyList(.extensionPrincipalClass)),
                ClassReference(
                    name: .runtime("CompressorExtension"), line: 18, origin: .propertyList(.proExtensionPrincipalClass)),
                ClassReference(
                    name: .runtime("WorkflowViewController"), line: 20,
                    origin: .propertyList(.proExtensionPrincipalViewControllerClass)),
                ClassReference(
                    name: .runtime("SceneDelegate"), line: 32, origin: .propertyList(.sceneDelegateClassName)),
                ClassReference(name: .runtime("UIWindowScene"), line: 34, origin: .propertyList(.sceneClassName)),
                ClassReference(
                    name: .runtime("CarPlaySceneDelegate"), line: 41, origin: .propertyList(.sceneDelegateClassName)),
                ClassReference(name: .runtime("FixtureDocument"), line: 50, origin: .propertyList(.documentClass)),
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

    @Test func aBinaryPropertyListIsReadWithoutLines() throws {
        let plist = try PropertyListSerialization.data(
            fromPropertyList: [
                "NSPrincipalClass": "BinaryApplication",
                "NSExtension": ["NSExtensionPrincipalClass": "Module.BinaryExtension"],
            ],
            format: .binary, options: 0)
        #expect(
            try ResourceFormat.propertyList.classReferences(in: plist) == [
                ClassReference(name: .runtime("BinaryApplication"), line: nil, origin: .propertyList(.principalClass)),
                ClassReference(
                    name: .qualified(module: .named("Module"), name: "BinaryExtension"), line: nil,
                    origin: .propertyList(.extensionPrincipalClass)),
            ])
        #expect(throws: ResourceError.self) { try ResourceFormat.propertyList.classReferences(in: plist.dropLast(8)) }
    }

    @Test func anOldStylePropertyListIsReadWithLines() throws {
        let plist = """
            {
                NSPrincipalClass = OldStyleApplication;
                NSExtension = { NSExtensionPrincipalClass = "App.OldStyleExtension"; };
            }
            """
        #expect(
            try ResourceFormat.propertyList.classReferences(in: Data(plist.utf8)) == [
                ClassReference(name: .runtime("OldStyleApplication"), line: 2, origin: .propertyList(.principalClass)),
                ClassReference(
                    name: .qualified(module: .named("App"), name: "OldStyleExtension"), line: 3,
                    origin: .propertyList(.extensionPrincipalClass)),
            ])
    }
}
