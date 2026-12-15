struct SourceID: Hashable {
    let rawValue: String

    static let us = SourceID(rawValue: "com.apple.keylayout.US")
    static let abc = SourceID(rawValue: "com.apple.keylayout.ABC")
}

struct AvailableSources {
    let ids: [SourceID]
    let preferred: SourceID?

    var fallback: SourceID? {
        [preferred, .us, .abc].compactMap { $0 }.first(where: ids.contains) ?? ids.first
    }
}

struct WindowRecord: Equatable, Identifiable {
    enum Origin { case newWindow, changed, fallback }
    let id: Int
    let source: SourceID
    let origin: Origin
}

/// Keep only the decision for this focus, including when no selection was needed.
struct FocusPlan: Equatable {
    enum Rule { case newWindow, remembered, fallback }
    let generation: Int
    let rule: Rule
    let initial: SourceID?
    let target: SourceID
    let superseded: SourceID?
}

/// Only a live ticket may cause a delayed write. Never attribute an input notification
/// to the window that just lost focus: the notification carries no window identity.
struct WindowMemory<Window: Hashable> {
    struct Restore: Equatable {
        let generation: Int
        let target: SourceID
        let initial: SourceID?
        let superseded: SourceID?
        let retry: Bool

        var needsSelection: Bool { initial != target || retry }
    }

    private(set) var focused: Window?
    private(set) var remembered: [Window: WindowRecord] = [:]
    private(set) var plan: FocusPlan?
    private(set) var pending: Restore?
    private var generation = 0
    private var nextNumber = 1

    mutating func focus(_ window: Window?, current: SourceID?, sources: AvailableSources) -> Restore? {
        guard window != focused else { return nil }
        let superseded = pending.flatMap { $0.needsSelection ? $0.target : $0.superseded }
        generation += 1
        focused = window
        plan = nil
        pending = nil
        guard let window, let fallback = sources.fallback else { return nil }
        let rule: FocusPlan.Rule
        if let previous = remembered[window] {
            if sources.ids.contains(previous.source) {
                rule = .remembered
            } else {
                rule = .fallback
                remembered[window] = WindowRecord(id: previous.id, source: fallback, origin: .fallback)
            }
        } else {
            rule = .newWindow
            remembered[window] = WindowRecord(id: nextNumber, source: fallback, origin: .newWindow)
            nextNumber += 1
        }
        guard let target = remembered[window]?.source else { return nil }
        plan = FocusPlan(
            generation: generation, rule: rule, initial: current, target: target, superseded: superseded)
        // No request to acknowledge and no earlier write to guard against.
        guard current != target || superseded != nil else { return nil }
        let ticket = Restore(
            generation: generation, target: target, initial: current,
            superseded: superseded, retry: false)
        pending = ticket
        return ticket
    }

    mutating func sourceChanged(_ source: SourceID) {
        guard let focused else { return }
        if let pending {
            if source == pending.target {
                self.pending = nil
                return
            }
            // A request can still be in flight. Reconcile these ambiguous signals at verification.
            if source == pending.initial || source == pending.superseded { return }
        }
        pending = nil
        guard let record = remembered[focused], record.source != source else { return }
        remembered[focused] = WindowRecord(id: record.id, source: source, origin: .changed)
    }

    mutating func verify(_ ticket: Restore, current: SourceID?) -> Restore? {
        guard pending == ticket else { return nil }
        pending = nil
        guard let current, current != ticket.target else { return nil }
        if current != ticket.initial && current != ticket.superseded {
            sourceChanged(current)
            return nil
        }
        guard !ticket.retry else { return nil }
        let retry = Restore(
            generation: ticket.generation, target: ticket.target, initial: current,
            superseded: ticket.superseded, retry: true)
        pending = retry
        return retry
    }

    mutating func forget(_ window: Window) {
        remembered.removeValue(forKey: window)
        if focused == window {
            focused = nil
            plan = nil
            pending = nil
        }
    }
}
