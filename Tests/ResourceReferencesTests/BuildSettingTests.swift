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
                ClassReference(name: .runtime("FixtureApplication"), line: 6, origin: .buildSetting(.principalClass)),
                ClassReference(
                    name: .qualified(module: .product, name: "DebugApplication"), line: 7,
                    origin: .buildSetting(.principalClass)),
                ClassReference(
                    name: .qualified(module: .named("Watch"), name: "ComplicationSource"), line: 8,
                    origin: .buildSetting(.complicationPrincipalClass)),
                ClassReference(
                    name: .unresolved("$(inherited)"), line: 9, origin: .buildSetting(.extensionDelegateClassName)),
            ])
    }

    @Test func aLineThatAssignsNoSettingIsAnError() {
        let xcconfig = "PRODUCT_NAME = Fixture\nINFOPLIST_KEY_NSPrincipalClass FixtureApplication\n"
        #expect {
            try ResourceFormat.buildConfiguration.classReferences(in: Data(xcconfig.utf8))
        } throws: { ($0 as? ResourceError)?.line == 2 }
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
                            "INFOPLIST_KEY_WKExtensionDelegateClassName[sdk=watchos*]" = "Watch.\U0045xtensionDelegate";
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
                            INFOPLIST_KEY_CLKComplicationPrincipalClass = ComplicationSource;
                            // A line comment.
                            INFOPLIST_KEY_NSPrincipalClass = "";
                        };
                        name = Release;
                    };
                    A3 = {
                        isa = PBXNativeTarget;
                        INFOPLIST_KEY_NSPrincipalClass = OutsideBuildSettings;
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
                    origin: .buildSetting(.principalClass)),
                ClassReference(
                    name: .qualified(module: .named("Watch"), name: "ExtensionDelegate"), line: 10,
                    origin: .buildSetting(.extensionDelegateClassName)),
                ClassReference(
                    name: .runtime("ComplicationSource"), line: 22, origin: .buildSetting(.complicationPrincipalClass)),
            ])
    }

    @Test(arguments: [
        ("{\n    buildSettings = {\n        INFOPLIST_KEY_NSPrincipalClass = \"Fixture;\n    };\n}", 3),
        ("{\n    /* objects\n    buildSettings = {};\n}", 2),
        ("{\n    buildSettings = {\n        INFOPLIST_KEY_NSPrincipalClass = Fixture\n    };\n}", 4),
    ])
    func aMalformedXcodeProjectIsAnErrorOnItsLine(project: String, line: Int) {
        #expect {
            try ResourceFormat.xcodeProject.classReferences(in: Data(project.utf8))
        } throws: { ($0 as? ResourceError)?.line == line }
    }
}
