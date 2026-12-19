import AppKit
@preconcurrency import ApplicationServices
import ServiceManagement

@main
@MainActor
final class Application: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let monitor = Monitor()
    private lazy var inspector = InspectorPanel(monitor: monitor)
    private let menu = NSMenu()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    static func main() {
        let app = NSApplication.shared
        let delegate = Application()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.delegate = self
        menu.autoenablesItems = false
        status.menu = menu
        monitor.permissionChanged = { [weak self] in self?.updateIcon() }
        monitor.start()
        updateIcon()
        if !monitor.trusted { explainAccess() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Preferences.hidden = false
        updateIcon()
        return true
    }

    private func updateIcon() {
        status.isVisible = !Preferences.hidden || !monitor.trusted
        status.button?.updateIcon(trusted: monitor.trusted, paused: Preferences.paused)
    }

    private func explainAccess() {
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("access.title", comment: "")
        alert.informativeText = NSLocalizedString("access.detail", comment: "")
        alert.addButton(withTitle: NSLocalizedString("access.open", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("later", comment: ""))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { openAccess() }
    }

    @objc private func openAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        if !AXIsProcessTrustedWithOptions(options as CFDictionary),
            let url = URL(
                string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        {
            NSWorkspace.shared.open(url)
        }
    }

    private func item(_ title: String, _ action: Selector? = nil, checked: Bool = false, value: String? = nil)
        -> NSMenuItem
    {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        entry.isEnabled = action != nil
        entry.state = checked ? .on : .off
        entry.representedObject = value
        return entry
    }

    private func submenu(_ title: String) -> NSMenu {
        let parent = item(title)
        parent.isEnabled = true
        let child = NSMenu(title: title)
        child.autoenablesItems = false
        parent.submenu = child
        menu.addItem(parent)
        return child
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(item(NSLocalizedString("inspect.open", comment: ""), #selector(showInspector)))
        menu.addItem(.separator())
        if !monitor.trusted {
            menu.addItem(item(NSLocalizedString("access.open", comment: ""), #selector(openAccess)))
        } else if monitor.failed {
            menu.addItem(item(NSLocalizedString("unavailable", comment: "")))
        }
        menu.addItem(
            item(NSLocalizedString("enabled", comment: ""), #selector(toggle), checked: !Preferences.paused))
        addSources()
        addExclusions()
        menu.addItem(.separator())
        let status = SMAppService.mainApp.status
        let login =
            status == .requiresApproval
            ? NSLocalizedString("login.approve", comment: "") : NSLocalizedString("login", comment: "")
        menu.addItem(item(login, #selector(toggleLogin), checked: status == .enabled))
        menu.addItem(item(NSLocalizedString("hide", comment: ""), #selector(hide)))
        menu.addItem(.separator())
        let quit = item(NSLocalizedString("quit", comment: ""), #selector(quit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func addSources() {
        let sources = InputSource.enabled
        let preferred = Preferences.preferred
        let active = AvailableSources(ids: sources.map(\.id), preferred: preferred).fallback
        let name = sources.first { $0.id == active }?.name ?? "—"
        let child = submenu(String(format: NSLocalizedString("default.format", comment: ""), name))
        child.addItem(
            item(NSLocalizedString("automatic", comment: ""), #selector(choose), checked: preferred == nil))
        child.addItem(.separator())
        if let preferred, !sources.contains(where: { $0.id == preferred }) {
            child.addItem(item(NSLocalizedString("default.missing", comment: "")))
        }
        for source in sources {
            let entry = item(
                source.name, #selector(choose), checked: preferred == source.id, value: source.id.rawValue)
            entry.toolTip = source.id.rawValue
            child.addItem(entry)
        }
    }

    private func addExclusions() {
        let child = submenu(NSLocalizedString("exclude", comment: ""))
        let excluded = Preferences.excluded
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let ids = excluded.union(apps.compactMap(\.bundleIdentifier))
        let entries = ids.map { id in
            (id, apps.first { $0.bundleIdentifier == id }?.localizedName ?? id)
        }.sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
        for (id, name) in entries {
            let entry = item(name, #selector(toggleExclusion), checked: excluded.contains(id), value: id)
            entry.toolTip = id
            child.addItem(entry)
        }
    }

    @objc private func showInspector() { inspector.show() }

    @objc private func toggle() {
        Preferences.paused.toggle()
        monitor.refresh()
        updateIcon()
    }

    @objc private func choose(_ sender: NSMenuItem) {
        Preferences.preferred = (sender.representedObject as? String).map(SourceID.init)
    }

    @objc private func toggleExclusion(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        Preferences.excluded.formSymmetricDifference([id])
        monitor.refresh()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc private func hide() {
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("hide.title", comment: "")
        alert.informativeText = NSLocalizedString("hide.detail", comment: "")
        alert.addButton(withTitle: NSLocalizedString("hide.confirm", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("cancel", comment: ""))
        if alert.runModal() == .alertFirstButtonReturn {
            Preferences.hidden = true
            updateIcon()
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

extension NSStatusBarButton {
    func updateIcon(trusted: Bool, paused: Bool) {
        let symbol = !trusted ? "exclamationmark.triangle" : paused ? "pause.circle" : "macwindow"
        // A tool tip can linger after the menu bar auto-hides. Keep the name on the image for VoiceOver.
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Per Window IME")
    }
}
