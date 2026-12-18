import Foundation
import Testing

@testable import PerWindowIME

private func sample(
    blocked: FocusBlock? = nil, current: SourceID? = .us, failed: Bool = false,
    pending: WindowMemory<WindowKey>.Restore? = nil, selections: SelectionCounter.Totals = .init()
) -> Inspection {
    let app = Inspection.Process(id: 7, name: "Editor", bundle: "test.editor", notifications: [])
    let windows = [
        Inspection.Window(process: app, record: .init(id: 1, source: .abc, origin: .newWindow)),
        Inspection.Window(process: app, record: .init(id: 3, source: .us, origin: .changed)),
    ]
    return Inspection(
        front: app, focused: blocked == nil ? 3 : nil, blocked: blocked,
        windows: windows, processes: [app], current: current, preferred: .abc,
        sources: [.init(id: .us, name: "US")], excluded: [], selections: selections,
        plan: nil, results: [], pending: pending, failed: failed,
        trusted: blocked != .permission, paused: blocked == .paused, hidden: false, login: .notRegistered)
}

@Test func inspectActualAndRememberedSeparately() {
    let model = sample(current: .abc)
    #expect(model.active?.record.source == .us)
    #expect(model.defaultSource == .us)
    #expect(model.current == .abc)
    #expect(model.state == .mismatch)
    #expect(model.name(.abc) == SourceID.abc.rawValue)
    #expect(model.name(.us) == "US")
    #expect(sample().state == .matched)
    #expect(sample(current: nil, failed: true).state == .failed)
}

@Test(arguments: [
    FocusBlock.permission, .paused, .excluded, .secure, .changing, .panel, .noWindow, .noApp, .nonstandardApp,
])
func skippedWindowDoesNotClaimAnotherWindowsMemory(reason: FocusBlock) {
    let model = sample(blocked: reason)
    #expect(model.state == .skipped(reason))
    #expect(model.active == nil)
    #expect(model.windows.count == 2)
}

@Test func pendingSelectionIsNotFinalFailure() {
    let ticket = WindowMemory<WindowKey>.Restore(
        generation: 2, target: .us, initial: .abc, superseded: nil, retry: true)
    #expect(sample(current: .abc, failed: true, pending: ticket).state == .retrying)
}

@Test func sessionTotalsRemainVisibleWithoutAFocusPlan() {
    var counter = SelectionCounter()
    let before = sample(blocked: .paused, selections: counter.totals)
    counter.record(status: -50, retry: true, elapsed: .zero)
    let after = sample(blocked: .paused, selections: counter.totals)
    #expect(before != after)
    #expect(before.selections == .init())
    #expect(after.selections == .init(requests: 1, failures: 1, retries: 1, peakPerSecond: 1))
    #expect(after.plan == nil && after.results.isEmpty)
    #expect(after.state == .skipped(.paused))
    #expect(sample(selections: counter.totals).state == .matched)
}

@Test func localizedInspectorKeys() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    func keys(_ locale: String) throws -> Set<String> {
        let data = try Data(
            contentsOf: root.appendingPathComponent("Resources/\(locale).lproj/Localizable.strings"))
        let strings = try PropertyListSerialization.propertyList(from: data, format: nil)
        let table = try #require(strings as? [String: String])
        return Set(table.keys)
    }
    let english = try keys("en")
    let chinese = try keys("zh-Hans")
    #expect(english == chinese)
    let sources = root.appendingPathComponent("Sources/PerWindowIME")
    for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
    where file.pathExtension == "swift" {
        let swift = try String(contentsOf: file, encoding: .utf8)
        for key in swift.components(separatedBy: "\"") where key.hasPrefix("inspect.") {
            #expect(chinese.contains(key))
        }
    }
}
