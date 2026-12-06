@testable import Access
import AccessSupport
import Testing

public func testHelper() -> Int { // expect: redundant-public public function 'testHelper()'
    1
}

@Test func access() {
    _ = (TestedOnly(), makeSupported())
    #expect(testHelper() == 1)
}
