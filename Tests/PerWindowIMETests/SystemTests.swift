import ApplicationServices
import Testing

@testable import PerWindowIME

@Test @MainActor func readOnlySourceInventory() throws {
    let enabled = InputSource.enabled
    #expect(!enabled.isEmpty)
    #expect(enabled.allSatisfy { !$0.id.rawValue.isEmpty && !$0.name.isEmpty })
    let active = try #require(InputSource.current)
    #expect(enabled.contains { $0.id == active })
}

@Test func axIdentityIncludesProcess() {
    let item = AXUIElementCreateSystemWide()
    let a = WindowKey(pid: 1, element: item)
    let copy = WindowKey(pid: 1, element: item)
    let other = WindowKey(pid: 2, element: item)
    #expect(Set([a, copy, other]).count == 2)
}
