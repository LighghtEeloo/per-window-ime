import SwiftUI
import Testing

@testable import PerWindowIME

@MainActor private final class Expansion: ObservableObject {
    @Published var outer = false
    @Published var inner = false
}

private struct Fixture: View {
    @ObservedObject var state: Expansion

    var body: some View {
        DisclosureGroup(isExpanded: $state.outer) {
            DisclosureGroup(isExpanded: $state.inner) {
                Text("Detail").textSelection(.enabled).frame(height: 30)
            } label: {
                HStack {
                    Text("Child")
                    Spacer()
                    Text("ABC")
                }
            }
        } label: {
            HStack {
                Text("Windows")
                Spacer()
                Text("2")
            }
        }
        .disclosureGroupStyle(InspectorDisclosureStyle())
        .frame(width: 380, height: 240, alignment: .topLeading)
    }
}

@Test @MainActor func disclosureHitTargets() async throws {
    _ = NSApplication.shared
    let state = Expansion()
    let content = Fixture(state: state)
    let frame = NSRect(x: 0, y: 0, width: 380, height: 240)
    let panel = NSPanel(
        contentRect: frame, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    let host = NSHostingView(rootView: content)
    panel.contentView = host
    // SwiftUI needs a mounted panel. Keep it invisible and dispatch events within the test process.
    panel.alphaValue = 0
    panel.orderFrontRegardless()
    defer { panel.close() }
    try await Task.sleep(for: .milliseconds(50))

    func click(x: CGFloat, y: CGFloat) async throws {
        host.layoutSubtreeIfNeeded()
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: frame.height - y),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
            NSApp.sendEvent(try #require(event))
        }
        try await Task.sleep(for: .milliseconds(35))
    }

    // Exercise empty space near both vertical edges, not just the label or arrow.
    try await click(x: 200, y: 5)
    try #require(state.outer)
    try await click(x: 200, y: 74)
    #expect(state.outer && state.inner)
    try await click(x: 45, y: 95)  // Details must not toggle either header.
    #expect(state.outer && state.inner)
    try await click(x: 350, y: 60)
    #expect(state.outer && !state.inner)
    try await click(x: 366, y: 39)
    #expect(!state.outer)
    try await click(x: 13, y: 22)
    #expect(state.outer)
    try await click(x: 50, y: 22)
    #expect(!state.outer)
}
