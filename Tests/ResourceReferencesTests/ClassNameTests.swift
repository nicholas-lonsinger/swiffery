import Testing

@testable import ResourceReferences

struct ClassNameTests {
    @Test(arguments: [
        ("NSApplication", ClassName.runtime("NSApplication")),
        ("App.Delegate", .qualified(module: .named("App"), name: "Delegate")),
        ("App.Outer.Inner", .qualified(module: .named("App"), name: "Outer.Inner")),
        ("$(PRODUCT_MODULE_NAME).Delegate", .qualified(module: .product, name: "Delegate")),
        ("${PRODUCT_MODULE_NAME}.Outer.Inner", .qualified(module: .product, name: "Outer.Inner")),
        ("$(PRODUCT_MODULE_NAME)", .unresolved("$(PRODUCT_MODULE_NAME)")),
        ("$(PRODUCT_MODULE_NAME).$(SUFFIX)", .unresolved("$(PRODUCT_MODULE_NAME).$(SUFFIX)")),
        (
            "$(PRODUCT_MODULE_NAME:c99extidentifier).Delegate",
            .unresolved("$(PRODUCT_MODULE_NAME:c99extidentifier).Delegate")
        ),
        ("$(PRODUCT_NAME).Delegate", .unresolved("$(PRODUCT_NAME).Delegate")),
        ("Prefix$(SUFFIX)", .unresolved("Prefix$(SUFFIX)")),
        (".Delegate", .runtime(".Delegate")),
        ("App.", .runtime("App.")),
    ])
    func aWrittenValueNamesAClass(written: String, name: ClassName) {
        #expect(ClassName(written: written) == name)
    }

    @Test func anEmptyValueNamesNoClass() {
        #expect(ClassName(written: "") == nil)
    }

    @Test(arguments: [
        ("Info.plist", ResourceFormat?.some(.propertyList)),
        ("Settings.PLIST", .propertyList),
        ("project.pbxproj", .xcodeProject),
        ("Fixture.sdef", .scriptingDefinition),
        ("Debug.xcconfig", .buildConfiguration),
        ("Fixture.swift", nil),
        ("Fixture.sdef.orig", nil),
        ("plist", nil),
        (".plist", nil),
    ])
    func aFileNameGivesItsFormat(fileName: String, format: ResourceFormat?) {
        #expect(ResourceFormat(fileName: fileName) == format)
    }
}
