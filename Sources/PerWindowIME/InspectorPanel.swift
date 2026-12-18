import SwiftUI

@MainActor
final class InspectorPanel: NSObject, NSWindowDelegate {
    private let monitor: Monitor
    private var panel: NSPanel?
    private var queued = false

    init(monitor: Monitor) {
        self.monitor = monitor
    }

    func show() {
        if let panel {
            panel.orderFrontRegardless()
            return
        }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 540),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.title = NSLocalizedString("inspect.title", comment: "")
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        let model = InspectorModel(monitor.inspect())
        let view = NSHostingView(rootView: InspectorView(model: model))
        view.sizingOptions = []
        panel.contentView = view
        panel.contentMinSize = NSSize(width: 380, height: 290)
        panel.center()
        panel.setFrameAutosaveName("PerWindowIMEInspector")
        self.panel = panel

        // Wait until the current notification (including any source change) has finished.
        monitor.stateChanged = { [weak self, weak model] in
            guard let self, !self.queued else { return }
            self.queued = true
            DispatchQueue.main.async { [weak self, weak model] in
                self?.queued = false
                guard let self, let model else { return }
                let value = self.monitor.inspect()
                if model.value != value { model.value = value }
            }
        }
        panel.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        monitor.stateChanged = nil
        panel = nil
    }
}

@MainActor
final class InspectorModel: ObservableObject {
    @Published var value: Inspection
    init(_ value: Inspection) { self.value = value }
}
