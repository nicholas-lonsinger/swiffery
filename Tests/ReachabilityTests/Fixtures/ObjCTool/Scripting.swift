import Foundation

// Scripting.sdef names it by the name `@objc` gives it.
@objc(ScriptedThing)
final class ScriptedSwiftName: NSObject {
    @objc var label: String {
        labelText()
    }
}

func labelText() -> String {
    ""
}

enum ScriptingTerms {
    // Scripting.sdef names it by the name `@objc` gives it, wherever it is declared.
    @objc(NestedScriptedThing)
    final class Nested: NSObject {}
}

// Scripting.sdef names it by the runtime name `@_objcRuntimeName` gives it.
@_objcRuntimeName(ScriptedRuntimeName)
final class ScriptedByRuntimeName: NSObject {}

// Scripting.sdef names it by the name `@objc` gives it, by which the runtime does not find it: `@_objcRuntimeName`
// gives the runtime name.
@objc(ScriptedObjCName) @_objcRuntimeName(RenamedAtRunTime)
final class ScriptedByObjCName: NSObject {} // expect: unused class 'ScriptedByObjCName'

// Scripting.sdef names it by its Swift name, by which the runtime does not find it.
final class ScriptedBySwiftName: NSObject {} // expect: unused class 'ScriptedBySwiftName'

// Info.plist names it as `ObjCTool.QualifiedBySwiftName`, by which the runtime finds it whatever `@objc` names it.
@objc(QualifiedRuntimeName)
final class QualifiedBySwiftName: NSObject {}

// Info.plist names it as `ObjCTool.OnlyRuntimeName`, by which the runtime does not find it.
@objc(OnlyRuntimeName)
final class QualifiedByRuntimeName: NSObject {} // expect: unused class 'QualifiedByRuntimeName'
