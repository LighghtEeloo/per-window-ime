import AppKit
import ApplicationServices
import Testing

@testable import PerWindowIME

@Test @MainActor func statusIconHasAccessibleNameWithoutHoverToolTip() {
    _ = NSApplication.shared
    let button = NSStatusBarButton(frame: .zero)
    for (trusted, paused) in [(true, false), (true, true), (false, false)] {
        button.updateIcon(trusted: trusted, paused: paused)
        #expect(button.toolTip == nil)
        #expect(button.accessibilityLabel() == "Per Window IME")
    }
}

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
