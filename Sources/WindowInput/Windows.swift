import AppKit
import ApplicationServices

extension AXUIElement {
    fileprivate func value(_ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &result) == .success else {
            return nil
        }
        return result
    }

    fileprivate func element(_ attribute: String) -> AXUIElement? {
        guard let item = value(attribute), CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        return (item as! AXUIElement)
    }
}

struct WindowKey: Hashable {
    let pid: pid_t
    let element: AXUIElement

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pid == rhs.pid && CFEqual(lhs.element, rhs.element)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(pid)
        hasher.combine(CFHash(element))
    }
}

enum FocusBlock: Error {
    case permission, paused, noApp, nonstandardApp, excluded, noWindow, panel, secure, changing
}

/// AX observers are per process. Bind their sources exclusively to the main run loop.
/// The monitor owns its observers and removes the sources before dropping a process.
@MainActor
final class WindowObserver {
    let pid: pid_t
    private let app: AXUIElement
    private var observer: AXObserver?
    private(set) var notifications: [String] = []
    var changed: () -> Void = {}
    var destroyed: (WindowKey) -> Void = { _ in }

    init(pid: pid_t) {
        self.pid = pid
        app = AXUIElementCreateApplication(pid)
        let callback: AXObserverCallback = { _, element, notification, context in
            guard let context else { return }
            let owner = Unmanaged<WindowObserver>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated {
                if notification as String == kAXUIElementDestroyedNotification {
                    owner.destroyed(WindowKey(pid: owner.pid, element: element))
                }
                owner.changed()
            }
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        for name in [
            kAXFocusedWindowChangedNotification, kAXFocusedUIElementChangedNotification,
            kAXWindowCreatedNotification,
        ] {
            if listen(app, name) { notifications.append(name) }
        }
    }

    private func listen(_ element: AXUIElement, _ name: String) -> Bool {
        guard let observer else { return false }
        return AXObserverAddNotification(
            observer, element, name as CFString, Unmanaged.passUnretained(self).toOpaque()) == .success
    }

    func observeDestruction(of window: WindowKey) {
        _ = listen(window.element, kAXUIElementDestroyedNotification)
    }

    func stop() {
        guard let observer else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        self.observer = nil
    }

    func focusedWindow() -> Result<WindowKey, FocusBlock> {
        guard let window = app.element(kAXFocusedWindowAttribute) else { return .failure(.noWindow) }
        guard window.value(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole
        else { return .failure(.panel) }
        if let field = app.element(kAXFocusedUIElementAttribute) {
            let subrole = field.value(kAXSubroleAttribute) as? String
            if subrole == kAXSecureTextFieldSubrole { return .failure(.secure) }
            if let owner = field.element(kAXWindowAttribute), !CFEqual(owner, window) {
                return .failure(.changing)
            }
        }
        return .success(WindowKey(pid: pid, element: window))
    }
}
