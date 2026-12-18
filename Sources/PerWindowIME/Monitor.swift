import AppKit
import Carbon
import ServiceManagement

@MainActor
final class Monitor: NSObject {
    private typealias Memory = WindowMemory<WindowKey>
    private var memory = Memory()
    private var observers: [pid_t: WindowObserver] = [:]
    private var sources = InputSource.enabled
    private var timer: Timer?
    private var queued = false
    private var verification: Task<Void, Never>?
    private var blocked: FocusBlock?
    private var selectionResults: [OSStatus] = []
    private let started = ContinuousClock.now
    private var selections = SelectionCounter()
    var stateChanged: (() -> Void)?
    var permissionChanged: () -> Void = {}
    private(set) var trusted = AXIsProcessTrusted()
    private(set) var failed = false

    private var available: AvailableSources {
        AvailableSources(ids: sources.map(\.id), preferred: Preferences.preferred)
    }

    func start() {
        // Bound AX calls on windows and fields too, not just the application element.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.1)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
            NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
        ] {
            workspace.addObserver(self, selector: #selector(workspaceChanged), name: name, object: nil)
        }
        workspace.addObserver(
            self, selector: #selector(terminated), name: NSWorkspace.didTerminateApplicationNotification,
            object: nil)
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            self, selector: #selector(inputChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil,
            suspensionBehavior: .deliverImmediately)
        center.addObserver(
            self, selector: #selector(sourcesChanged),
            name: Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String), object: nil,
            suspensionBehavior: .deliverImmediately)
        let timer = Timer(
            timeInterval: 1.5, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    func stop() {
        timer?.invalidate()
        verification?.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        for observer in observers.values { observer.stop() }
        observers.removeAll()
    }

    @objc private func terminated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        let pid = app.processIdentifier
        observers.removeValue(forKey: pid)?.stop()
        for key in memory.remembered.keys where key.pid == pid {
            memory.forget(key)
        }
        schedule()
    }

    @objc private func workspaceChanged(_ note: Notification) { schedule() }
    @objc private func tick(_ timer: Timer) {
        let previous = memory.focused
        refresh()
        // Reconcile a missed notification only on a stable window, never after a failed selection.
        if let previous, previous == memory.focused, memory.pending == nil, !failed,
            let current = InputSource.current, available.ids.contains(current),
            memory.remembered[previous]?.source != current
        {
            memory.sourceChanged(current)
        }
    }

    private func schedule() {
        guard !queued else { return }
        queued = true
        DispatchQueue.main.async { [weak self] in
            self?.queued = false
            self?.refresh()
        }
    }

    @objc private func sourcesChanged(_ note: Notification) {
        sources = InputSource.enabled
        _ = memory.focus(nil, current: nil, sources: available)
        schedule()
    }

    @objc private func inputChanged(_ note: Notification) {
        // TIS notifications are global. Resolve the real foreground window before learning.
        let before = memory.focused
        refresh()
        guard let before, before == memory.focused, let current = InputSource.current,
            available.ids.contains(current)
        else { return }
        memory.sourceChanged(current)
        if memory.pending == nil { failed = false }
    }

    private func activeWindow() -> Result<WindowKey, FocusBlock> {
        guard trusted else { return .failure(.permission) }
        guard !Preferences.paused else { return .failure(.paused) }
        guard let app = NSWorkspace.shared.frontmostApplication else { return .failure(.noApp) }
        guard app.activationPolicy == .regular, let id = app.bundleIdentifier else {
            return .failure(.nonstandardApp)
        }
        guard !Preferences.excluded.contains(id) else { return .failure(.excluded) }
        let pid = app.processIdentifier
        if observers[pid] == nil {
            let observer = WindowObserver(pid: pid)
            observer.changed = { [weak self] in self?.schedule() }
            observer.destroyed = { [weak self] window in self?.memory.forget(window) }
            observers[pid] = observer
        }
        guard let result = observers[pid]?.focusedWindow(),
            NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        else { return .failure(.changing) }
        return result
    }

    func refresh() {
        let permission = AXIsProcessTrusted()
        if trusted != permission {
            trusted = permission
            if !trusted {
                for observer in observers.values { observer.stop() }
                observers.removeAll()
                memory = Memory()
            }
            permissionChanged()
        }
        defer { stateChanged?() }
        let key: WindowKey?
        switch activeWindow() {
        case .failure(let reason):
            blocked = reason
            key = nil
        case .success(let window):
            blocked = nil
            key = window
        }
        guard key != memory.focused else { return }
        verification?.cancel()
        selectionResults.removeAll()
        failed = false
        if let key, memory.remembered[key] == nil {
            observers[key.pid]?.observeDestruction(of: key)
        }
        if let restore = memory.focus(key, current: InputSource.current, sources: available) {
            apply(restore)
        }
    }

    private func apply(_ ticket: Memory.Restore) {
        if ticket.needsSelection {
            let elapsed = started.duration(to: .now)
            let status = sources.first { $0.id == ticket.target }?.select()
            selections.record(status: status, retry: ticket.retry, elapsed: elapsed)
            if let status { selectionResults.append(status) }
            failed = status != noErr
            // A synchronous readback lets the user immediately switch back to the old source,
            // even if TIS coalesces the two notifications.
            if !failed, InputSource.current == ticket.target {
                memory.sourceChanged(ticket.target)
                return
            }
        }
        verification = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(110)) } catch { return }
            guard let self, self.memory.pending == ticket else { return }
            self.refresh()
            guard self.memory.pending == ticket else { return }
            let current = InputSource.current
            if let retry = self.memory.verify(ticket, current: current) {
                self.apply(retry)
            } else {
                self.failed = self.memory.focused.flatMap { self.memory.remembered[$0]?.source } != current
            }
        }
    }
}

extension Monitor {
    func inspect() -> Inspection {
        let processes = observers.mapValues {
            Inspection.Process.read($0.pid, notifications: $0.notifications)
        }
        let windows = memory.remembered.map { key, record in
            Inspection.Window(
                process: processes[key.pid] ?? .read(key.pid, notifications: []), record: record)
        }.sorted { $0.id < $1.id }
        let front = NSWorkspace.shared.frontmostApplication.map {
            processes[$0.processIdentifier] ?? .read($0.processIdentifier, notifications: [])
        }
        let excluded = Preferences.excluded.sorted().map { id in
            let name = NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName
            return Inspection.Exclusion(id: id, name: name)
        }
        return Inspection(
            front: front, focused: memory.focused.flatMap { memory.remembered[$0]?.id },
            blocked: blocked, windows: windows, processes: processes.values.sorted { $0.id < $1.id },
            current: InputSource.current, preferred: Preferences.preferred,
            sources: sources.map { .init(id: $0.id, name: $0.name) },
            excluded: excluded, selections: selections.totals, plan: memory.plan,
            results: memory.plan == nil ? [] : selectionResults, pending: memory.pending,
            failed: failed, trusted: trusted, paused: Preferences.paused, hidden: Preferences.hidden,
            login: SMAppService.mainApp.status)
    }
}
