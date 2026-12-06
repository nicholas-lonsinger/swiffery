extension StoreModel {
    /// The first-party modules whose code only tests run.
    ///
    /// A module is a test module when it defines a test declaration or is named; it is test-only when at least one
    /// module depends on it and every module that does is a test or test-only module.
    func testModules(definingTests: Set<ModuleID>, named: Set<ModuleID>) -> Set<ModuleID> {
        var dependents = [[ModuleID]](repeating: [], count: modules.count)
        for (module, dependencies) in dependencies.enumerated() {
            for dependency in dependencies {
                dependents[dependency].append(module)
            }
        }
        var tests = definingTests.union(named)
        var grew = true
        while grew {
            grew = false
            for module in modules.indices where !tests.contains(module) && !dependents[module].isEmpty {
                if dependents[module].allSatisfy(tests.contains) {
                    tests.insert(module)
                    grew = true
                }
            }
        }
        return tests
    }
}
