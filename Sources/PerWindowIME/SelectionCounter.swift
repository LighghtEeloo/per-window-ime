import Carbon

/// Counts actual TIS calls across focus changes, independent of verification and window memory.
struct SelectionCounter {
    struct Totals: Equatable {
        var requests = 0
        var failures = 0
        var retries = 0
        var peakPerSecond = 0
    }

    private(set) var totals = Totals()
    private var second: Int64 = 0
    private var requestsThisSecond = 0

    mutating func record(status: OSStatus?, retry: Bool, elapsed: Duration) {
        guard let status else { return }  // No selectable source, so no system call.
        totals.requests += 1
        if status != noErr { totals.failures += 1 }
        if retry { totals.retries += 1 }

        // Fixed one-second intervals need only the current interval and the running maximum.
        let interval = elapsed.components.seconds
        if interval != second {
            second = interval
            requestsThisSecond = 0
        }
        requestsThisSecond += 1
        totals.peakPerSecond = max(totals.peakPerSecond, requestsThisSecond)
    }
}
