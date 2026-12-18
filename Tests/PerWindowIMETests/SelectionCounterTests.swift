import Testing

@testable import PerWindowIME

@Test func selectionRequestsIncludeSuccessfulAndFailedRetries() {
    var counter = SelectionCounter()
    #expect(counter.totals == .init())
    counter.record(status: 0, retry: false, elapsed: .zero)
    #expect(counter.totals == .init(requests: 1, failures: 0, retries: 0, peakPerSecond: 1))
    counter.record(status: -50, retry: false, elapsed: .milliseconds(100))
    counter.record(status: 0, retry: true, elapsed: .milliseconds(210))
    #expect(counter.totals == .init(requests: 3, failures: 1, retries: 1, peakPerSecond: 3))
    counter.record(status: 1, retry: true, elapsed: .milliseconds(320))
    #expect(counter.totals == .init(requests: 4, failures: 2, retries: 2, peakPerSecond: 4))
}

@Test func missingSourceDoesNotCountAsARequest() {
    var counter = SelectionCounter()
    counter.record(status: nil, retry: false, elapsed: .zero)
    #expect(counter.totals == .init())
    counter.record(status: -50, retry: false, elapsed: .milliseconds(10))
    let before = counter.totals
    counter.record(status: nil, retry: true, elapsed: .milliseconds(120))
    #expect(counter.totals == before)
}

@Test func peakUsesFixedSecondsFromLaunchAndSurvivesIdleTime() {
    var counter = SelectionCounter()
    counter.record(status: 0, retry: false, elapsed: .milliseconds(900))
    counter.record(status: 0, retry: false, elapsed: .nanoseconds(999_999_999))
    counter.record(status: 0, retry: false, elapsed: .seconds(1))
    #expect(counter.totals.peakPerSecond == 2)

    counter.record(status: 0, retry: false, elapsed: .seconds(86_400))
    #expect(counter.totals.peakPerSecond == 2)
    counter.record(status: 0, retry: false, elapsed: .seconds(86_400))
    #expect(counter.totals.peakPerSecond == 2)
    counter.record(status: -50, retry: true, elapsed: .seconds(86_400) + .milliseconds(999))
    #expect(counter.totals == .init(requests: 6, failures: 1, retries: 1, peakPerSecond: 3))
}
