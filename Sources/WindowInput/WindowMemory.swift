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
    private(set) var remembered: [Window: SourceID] = [:]
    private(set) var pending: Restore?
    private var generation = 0

    mutating func focus(_ window: Window?, current: SourceID?, sources: AvailableSources) -> Restore? {
        guard window != focused else { return nil }
        let superseded = pending.flatMap { $0.needsSelection ? $0.target : $0.superseded }
        generation += 1
        focused = window
        pending = nil
        guard let window, let fallback = sources.fallback else { return nil }
        let target = remembered[window].flatMap { sources.ids.contains($0) ? $0 : nil } ?? fallback
        remembered[window] = target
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
        remembered[focused] = source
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
            pending = nil
        }
    }
}
