import Testing

@testable import ResourceReferences

struct ClassNameTests {
    @Test(arguments: [
        ("NSApplication", ClassName.runtime("NSApplication")),
        ("App.Delegate", .qualified(module: .named("App"), name: "Delegate")),
        ("App.Outer.Inner", .unresolved("App.Outer.Inner")),
        ("$(PRODUCT_MODULE_NAME).Delegate", .qualified(module: .product, name: "Delegate")),
        ("${PRODUCT_MODULE_NAME}.Outer.Inner", .unresolved("${PRODUCT_MODULE_NAME}.Outer.Inner")),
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
        // Each mangled name below is one `NSStringFromClass` or the symbol table gives, or one `NSClassFromString`
        // finds or does not (`swiftc` 6.4.2, macOS 27.2).
        ("_TtC3Lib5Plain", .qualified(module: .named("Lib"), name: "Plain")),
        ("_TtC03Lib5Plain", .qualified(module: .named("Lib"), name: "Plain")),
        ("_TtC3Lib05Plain", .qualified(module: .named("Lib"), name: "Plain")),
        ("_TtC3Lib5Café", .qualified(module: .named("Lib"), name: "Café")),
        ("_TtC3Lib6日本", .qualified(module: .named("Lib"), name: "日本")),
        ("_TtC3Lib4Café", .unresolved("_TtC3Lib4Café")),
        ("_TtC3Lib5Plainx", .unresolved("_TtC3Lib5Plainx")),
        ("_TtC3Lib9Plain", .unresolved("_TtC3Lib9Plain")),
        ("_TtC3Lib0", .unresolved("_TtC3Lib0")),
        ("_TtCC3Lib5Outer5Inner", .unresolved("_TtCC3Lib5Outer5Inner")),
        ("_TtGC3Lib3GenSi_", .unresolved("_TtGC3Lib3GenSi_")),
        (
            "_TtC3LibP33_0727E756CD55951EFCAFC650B717C6A24Priv",
            .unresolved("_TtC3LibP33_0727E756CD55951EFCAFC650B717C6A24Priv")
        ),
        ("_TtCs12_SwiftObject", .unresolved("_TtCs12_SwiftObject")),
        ("Lib.`8Pure`", .qualified(module: .named("Lib"), name: "8Pure")),
        ("_TtC3Lib7`8Pure`", .qualified(module: .named("Lib"), name: "8Pure")),
        ("$(PRODUCT_MODULE_NAME).`8Pure`", .qualified(module: .product, name: "8Pure")),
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
