import AppKit
import ServiceManagement

/// A value-only view of the live state. No AX handles escape into the UI.
struct Inspection: Equatable {
    struct Process: Equatable, Identifiable {
        let id: pid_t
        let name: String
        let bundle: String?
        let notifications: [String]

        @MainActor
        static func read(_ pid: pid_t, notifications: [String]) -> Self {
            let app = NSRunningApplication(processIdentifier: pid)
            return Self(
                id: pid, name: app?.localizedName ?? app?.bundleIdentifier ?? "PID \(pid)",
                bundle: app?.bundleIdentifier, notifications: notifications)
        }
    }

    struct Window: Equatable, Identifiable {
        let process: Process
        let record: WindowRecord
        var id: Int { record.id }
    }

    struct Source: Equatable, Identifiable {
        let id: SourceID
        let name: String
    }

    struct Exclusion: Equatable, Identifiable {
        let id: String
        let name: String?
    }

    enum State: Equatable {
        case skipped(FocusBlock)
        case noSource, verifying, retrying, failed, mismatch, matched
    }

    let front: Process?
    let focused: Int?
    let blocked: FocusBlock?
    let windows: [Window]
    let processes: [Process]
    let current: SourceID?
    let preferred: SourceID?
    let sources: [Source]
    let excluded: [Exclusion]
    let selections: SelectionCounter.Totals
    let plan: FocusPlan?
    let results: [OSStatus]
    let pending: WindowMemory<WindowKey>.Restore?
    let failed: Bool
    let trusted: Bool
    let paused: Bool
    let hidden: Bool
    let login: SMAppService.Status

    var active: Window? { windows.first { $0.id == focused } }
    var defaultSource: SourceID? {
        AvailableSources(ids: sources.map(\.id), preferred: preferred).fallback
    }
    var state: State {
        if let blocked { return .skipped(blocked) }
        guard let active else { return .noSource }
        if let pending { return pending.retry ? .retrying : .verifying }
        if failed { return .failed }
        return current == active.record.source ? .matched : .mismatch
    }

    func name(_ id: SourceID?) -> String {
        sources.first { $0.id == id }?.name ?? id?.rawValue ?? "—"
    }
}
