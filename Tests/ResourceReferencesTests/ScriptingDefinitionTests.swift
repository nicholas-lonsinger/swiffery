import Foundation
import ResourceReferences
import Testing

struct ScriptingDefinitionTests {
    @Test func everyCocoaClassAttributeIsAReference() throws {
        let sdef = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE dictionary SYSTEM "file://localhost/System/Library/DTDs/sdef.dtd">
            <dictionary xmlns:xi="http://www.w3.org/2001/XInclude">
                <xi:include href="file:///System/Library/ScriptingDefinitions/CocoaStandard.sdef" xpointer="xpointer(/dictionary/suite)"/>
                <suite name="Fixture Suite" code="Fixt">
                    <cocoa class="FixtureSuite"/>
                    <class name="widget" code="Wdgt">
                        <cocoa class="WidgetObject"/>
                        <property name="size" code="Size" type="integer"><cocoa key="size"/></property>
                        <element type="gizmo"><cocoa key="gizmos" class="GizmoElement"/></element>
                        <contents name="body" code="Body" type="text"><cocoa key="body" class="BodyContents"/></contents>
                        <responds-to command="spin"><cocoa method="spin:" class="SpinResponder"/></responds-to>
                    </class>
                    <class-extension extends="application"><cocoa class="NSApplication"/></class-extension>
                    <command name="spin" code="FixtSpin">
                        <cocoa class="Fixture.SpinCommand"/>
                        <parameter name="speed" code="Sped" type="integer"><cocoa key="Speed" class="SpeedParameter"/></parameter>
                    </command>
                    <event name="spun" code="FixtSpun"><cocoa class="SpunEvent" name="spun"/></event>
                    <value-type name="picture" code="PICT"><cocoa class="NSImage"/></value-type>
                    <record-type name="point" code="Pont"><cocoa class="PointRecord"/><property name="x" code="XVal" type="real"/></record-type>
                    <enumeration name="mode" code="Mode"><cocoa class="ModeEnumeration"/><enumerator name="fast" code="Fast"><cocoa class="FastEnumerator" integer-value="1"/></enumerator></enumeration>
                    <class name="gizmo" code="Gzmo"><synonym name="gadget"><cocoa class="GizmoSynonym"/></synonym></class>
                    <class name="decoy" code="Dcoy"><cocoa key="k" method="m" name="n" string-value="Decoy"/></class>
                    <command name="wrap" code="FixtWrap"><cocoa
                        class="WrapCommand"/></command>
                </suite>
            </dictionary>
            """
        #expect(
            try ResourceFormat.scriptingDefinition.classReferences(in: Data(sdef.utf8)) == [
                ClassReference(name: .runtime("FixtureSuite"), line: 6, origin: .scriptingDefinition(element: "suite")),
                ClassReference(name: .runtime("WidgetObject"), line: 8, origin: .scriptingDefinition(element: "class")),
                ClassReference(
                    name: .runtime("GizmoElement"), line: 10, origin: .scriptingDefinition(element: "element")),
                ClassReference(
                    name: .runtime("BodyContents"), line: 11, origin: .scriptingDefinition(element: "contents")),
                ClassReference(
                    name: .runtime("SpinResponder"), line: 12, origin: .scriptingDefinition(element: "responds-to")),
                ClassReference(
                    name: .runtime("NSApplication"), line: 14, origin: .scriptingDefinition(element: "class-extension")),
                ClassReference(
                    name: .qualified(module: .named("Fixture"), name: "SpinCommand"), line: 16,
                    origin: .scriptingDefinition(element: "command")),
                ClassReference(
                    name: .runtime("SpeedParameter"), line: 17, origin: .scriptingDefinition(element: "parameter")),
                ClassReference(name: .runtime("SpunEvent"), line: 19, origin: .scriptingDefinition(element: "event")),
                ClassReference(
                    name: .runtime("NSImage"), line: 20, origin: .scriptingDefinition(element: "value-type")),
                ClassReference(
                    name: .runtime("PointRecord"), line: 21, origin: .scriptingDefinition(element: "record-type")),
                ClassReference(
                    name: .runtime("FastEnumerator"), line: 22, origin: .scriptingDefinition(element: "enumerator")),
                ClassReference(
                    name: .runtime("ModeEnumeration"), line: 22, origin: .scriptingDefinition(element: "enumeration")),
                ClassReference(
                    name: .runtime("GizmoSynonym"), line: 23, origin: .scriptingDefinition(element: "synonym")),
                ClassReference(
                    name: .runtime("WrapCommand"), line: 26, origin: .scriptingDefinition(element: "command")),
            ])
    }

    @Test func malformedXMLIsAnErrorOnItsLine() {
        let sdef = """
            <dictionary>
                <suite name="Fixture Suite" code="Fixt">
                    <cocoa class="FixtureSuite"/>
            </dictionary>
            <!-- More lines follow the error. -->

            """
        #expect {
            try ResourceFormat.scriptingDefinition.classReferences(in: Data(sdef.utf8))
        } throws: { ($0 as? ResourceError)?.line == 4 }
    }
}
