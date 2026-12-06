import Foundation
import ResourceReferences
import Testing

struct BuildSettingTests {
    @Test func aBuildConfigurationFileAssignsClassNamingSettings() throws {
        let xcconfig = """
            // Fixture.xcconfig
            #include "Base.xcconfig"
            #include? "Local.xcconfig"

            PRODUCT_NAME = Fixture
            INFOPLIST_KEY_NSPrincipalClass = FixtureApplication // the application's class
            INFOPLIST_KEY_NSPrincipalClass[sdk=macosx*][config=Debug] = $(PRODUCT_MODULE_NAME).DebugApplication
              INFOPLIST_KEY_CLKComplicationPrincipalClass=Watch.ComplicationSource
            INFOPLIST_KEY_WKExtensionDelegateClassName = $(inherited)
            INFOPLIST_KEY_NSExtensionPrincipalClass = NoSuchSetting
            INFOPLIST_KEY_NSPrincipalClass =
            OTHER_LDFLAGS[arch=x86_64] = -lfixture
            INFOPLIST_KEY_LSUIElement = YES
            """
        #expect(
            try ResourceFormat.buildConfiguration.classReferences(in: Data(xcconfig.utf8)) == [
                ClassReference(name: .runtime("FixtureApplication"), line: 6, origin: .buildSetting(["NSPrincipalClass"])),
                ClassReference(
                    name: .qualified(module: .product, name: "DebugApplication"), line: 7,
                    origin: .buildSetting(["NSPrincipalClass"])),
                ClassReference(
                    name: .qualified(module: .named("Watch"), name: "ComplicationSource"), line: 8,
                    origin: .buildSetting(["CLKComplicationPrincipalClass"])),
                ClassReference(
                    name: .unresolved("$(inherited)"), line: 9, origin: .buildSetting(["WKExtensionDelegateClassName"])),
            ])
    }

    @Test func aBuildConfigurationFileIsReadByXcodesGrammar() throws {
        let xcconfig =
            "\u{FEFF}// Fixture.xcconfig\r\n"
            + "INFOPLIST_KEY_NSPrincipalClass = FixtureApplication;\r\n"
            + "INFOPLIST_KEY_NSPrincipalClass [sdk=macosx*] = MacApplication ; // comment\r"
            + "INFOPLIST_KEY_CLKComplicationPrincipalClass = Complication \\\n"
            + "    Source\u{2028}"
            + "INFOPLIST_KEY_WKExtensionDelegateClassName = ExtensionDelegate\n"
        #expect(
            try ResourceFormat.buildConfiguration.classReferences(in: Data(xcconfig.utf8)) == [
                ClassReference(
                    name: .runtime("FixtureApplication"), line: 2, origin: .buildSetting(["NSPrincipalClass"])),
                ClassReference(name: .runtime("MacApplication"), line: 3, origin: .buildSetting(["NSPrincipalClass"])),
                ClassReference(
                    name: .runtime("Complication Source"), line: 4,
                    origin: .buildSetting(["CLKComplicationPrincipalClass"])),
                ClassReference(
                    name: .runtime("ExtensionDelegate"), line: 6, origin: .buildSetting(["WKExtensionDelegateClassName"])),
            ])
    }

    @Test(arguments: [
        ("PRODUCT_NAME = Fixture\nINFOPLIST_KEY_NSPrincipalClass FixtureApplication\n", 2),
        ("PRODUCT_NAME = Fixture\n#import \"Base.xcconfig\"\n", 2),
        ("PRODUCT_NAME = Fixture\n#include Base.xcconfig\n", 2),
        ("PRODUCT_NAME = Fixture\r\nINFOPLIST_KEY_NSPrincipalClass[sdk=macosx*\r\n", 2),
        ("PRODUCT_NAME = Fixture\rINFOPLIST_KEY_NSPrincipalClass[sdk] = Fixture\r", 2),
    ])
    func aLineOutsideTheGrammarIsAnErrorOnItsLine(xcconfig: String, line: Int) {
        #expect {
            try ResourceFormat.buildConfiguration.classReferences(in: Data(xcconfig.utf8))
        } throws: { ($0 as? ResourceError)?.line == line }
    }

    @Test func anXcodeProjectAssignsClassNamingSettingsInItsBuildSettings() throws {
        let project = #"""
            // !$*UTF8*$!
            {
                archiveVersion = 1;
                objects = {
            /* Begin XCBuildConfiguration section */
                    A1 /* Debug */ = {
                        isa = XCBuildConfiguration;
                        buildSettings = {
                            INFOPLIST_KEY_NSPrincipalClass = "$(PRODUCT_MODULE_NAME).ProjectApplication";
                            "INFOPLIST_KEY_WKExtensionDelegateClassName[sdk=watchos*]" = "Watch.\U0045xtension\UD83D\UDE00Delegate";
                            OTHER_LDFLAGS = (
                                "-lfixture",
                                "-ObjC",
                            );
                            PRODUCT_NAME = "$(TARGET_NAME)";
                        };
                        name = Debug;
                    };
                    A2 /* Release */ = {
                        isa = XCBuildConfiguration;
                        buildSettings = {
                            INFOPLIST_KEY_CLKComplicationPrincipalClass = "\103omplicationSource";
                            // A line comment.
                            INFOPLIST_KEY_NSPrincipalClass = "";
                        };
                        name = Release;
                    };
                    A3 = {
                        isa = PBXNativeTarget;
                    };
            /* End XCBuildConfiguration section */
                };
                rootObject = A3;
            }
            """#
        #expect(
            try ResourceFormat.xcodeProject.classReferences(in: Data(project.utf8)) == [
                ClassReference(
                    name: .qualified(module: .product, name: "ProjectApplication"), line: 9,
                    origin: .buildSetting(["NSPrincipalClass"])),
                ClassReference(
                    name: .qualified(module: .named("Watch"), name: "Extension😀Delegate"), line: 10,
                    origin: .buildSetting(["WKExtensionDelegateClassName"])),
                ClassReference(
                    name: .runtime("ComplicationSource"), line: 22, origin: .buildSetting(["CLKComplicationPrincipalClass"])),
            ])
    }

    @Test(arguments: [
        ("{\n    buildSettings = {\n        INFOPLIST_KEY_NSPrincipalClass = \"Fixture;\n    };\n}", 3),
        ("{\n    /* objects\n    buildSettings = {};\n}", 2),
        ("{\n    buildSettings = {\n        INFOPLIST_KEY_NSPrincipalClass = Fixture\n    };\n}", 4),
        ("{\n    buildSettings = {\n        INFOPLIST_KEY_NSPrincipalClass = (\n            Fixture,\n        );\n    };\n}", 3),
    ])
    func aMalformedXcodeProjectIsAnErrorOnItsLine(project: String, line: Int) {
        #expect {
            try ResourceFormat.xcodeProject.classReferences(in: Data(project.utf8))
        } throws: { ($0 as? ResourceError)?.line == line }
    }
}
