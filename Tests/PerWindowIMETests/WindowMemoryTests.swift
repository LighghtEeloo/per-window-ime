import Testing

@testable import PerWindowIME

private let pinyin = SourceID(rawValue: "pinyin")
private let sources = AvailableSources(ids: [.abc, pinyin, .us], preferred: nil)

@Test func defaultOrder() {
    #expect(sources.fallback == .us)
    #expect(AvailableSources(ids: [.abc, .us], preferred: .abc).fallback == .abc)
    #expect(AvailableSources(ids: [.abc], preferred: pinyin).fallback == .abc)
    #expect(AvailableSources(ids: [pinyin], preferred: nil).fallback == pinyin)
    #expect(AvailableSources(ids: [], preferred: .us).fallback == nil)
}

@Test func independentWindowsAndNewDefault() {
    var state = WindowMemory<Int>()
    #expect(state.focus(1, current: pinyin, sources: sources)?.target == .us)
    state.sourceChanged(.us)
    state.sourceChanged(pinyin)
    #expect(state.focus(1, current: pinyin, sources: sources) == nil)
    #expect(state.focus(2, current: pinyin, sources: sources)?.target == .us)
    let changed = AvailableSources(ids: sources.ids, preferred: .abc)
    #expect(state.focus(1, current: .us, sources: changed)?.target == pinyin)
    #expect(state.focus(2, current: pinyin, sources: changed)?.target == .us)
    #expect(state.focus(3, current: .us, sources: changed)?.target == .abc)
    state.forget(1)
    #expect(state.focus(1, current: .abc, sources: changed)?.target == .abc)
}

@Test func unavailableAndRemovedSources() {
    var state = WindowMemory<Int>()
    #expect(state.focus(1, current: nil, sources: .init(ids: [], preferred: nil)) == nil)
    #expect(state.remembered.isEmpty)
    _ = state.focus(2, current: .us, sources: sources)
    state.sourceChanged(pinyin)
    _ = state.focus(nil, current: pinyin, sources: sources)
    state.sourceChanged(.abc)
    #expect(state.remembered[2]?.source == pinyin)
    let reduced = AvailableSources(ids: [.abc], preferred: pinyin)
    #expect(state.focus(2, current: .us, sources: reduced)?.target == .abc)
}

@Test func rapidReturnSuppressesLateWrites() throws {
    var state = WindowMemory<Int>()
    _ = state.focus(1, current: .us, sources: sources)
    state.sourceChanged(pinyin)
    let oldTicket = state.focus(2, current: pinyin, sources: sources)
    let old = try #require(oldTicket)
    let backTicket = state.focus(1, current: pinyin, sources: sources)
    let back = try #require(backTicket)
    #expect(!back.needsSelection)
    state.sourceChanged(.us)
    #expect(state.remembered[1]?.source == pinyin)
    #expect(state.verify(old, current: .us) == nil)
    #expect(state.verify(back, current: .us)?.target == pinyin)
    state.sourceChanged(pinyin)
    #expect(state.pending == nil)
}

@Test func boundedRetryAndDestruction() throws {
    var state = WindowMemory<Int>()
    let firstTicket = state.focus(1, current: pinyin, sources: sources)
    let first = try #require(firstTicket)
    let retryTicket = state.verify(first, current: pinyin)
    let retry = try #require(retryTicket)
    #expect(retry.needsSelection)
    #expect(state.verify(retry, current: pinyin) == nil)
    #expect(state.pending == nil)
    #expect(state.remembered[1]?.source == .us)
    let nextTicket = state.focus(2, current: pinyin, sources: sources)
    let next = try #require(nextTicket)
    state.forget(2)
    state.sourceChanged(.abc)
    #expect(state.verify(next, current: pinyin) == nil)
    #expect(state.remembered.count == 1 && state.remembered[1]?.source == .us)
}

@Test func manualChangeWins() throws {
    var state = WindowMemory<Int>()
    let firstTicket = state.focus(1, current: pinyin, sources: sources)
    let first = try #require(firstTicket)
    state.sourceChanged(.abc)
    #expect(state.verify(first, current: .abc) == nil)
    #expect(state.remembered[1]?.source == .abc)
    let secondTicket = state.focus(2, current: pinyin, sources: sources)
    let second = try #require(secondTicket)
    state.sourceChanged(.us)
    state.sourceChanged(pinyin)
    #expect(state.verify(second, current: pinyin) == nil)
    #expect(state.remembered[2]?.source == pinyin)
}

@Test func noOpFocusDoesNotSuppressManualChanges() {
    var state = WindowMemory<Int>()
    #expect(state.focus(1, current: .us, sources: sources) == nil)
    #expect(state.remembered[1]?.source == .us)
    let changed = AvailableSources(ids: sources.ids, preferred: pinyin)
    #expect(state.focus(2, current: pinyin, sources: changed) == nil)
    state.sourceChanged(.us)
    #expect(state.remembered[2]?.source == .us)
    #expect(state.pending == nil)
}

@Test func switchingToUnmanagedContextCancelsRestore() throws {
    var state = WindowMemory<Int>()
    let ticket = state.focus(1, current: pinyin, sources: sources)
    let pending = try #require(ticket)
    _ = state.focus(nil, current: pinyin, sources: sources)
    state.sourceChanged(.abc)
    #expect(state.verify(pending, current: pinyin) == nil)
    #expect(state.remembered[1]?.source == .us)
}

@Test func noReadbackDoesNotRetryBlindly() throws {
    var state = WindowMemory<Int>()
    let ticket = state.focus(1, current: pinyin, sources: sources)
    let pending = try #require(ticket)
    #expect(state.verify(pending, current: nil) == nil)
    #expect(state.pending == nil)
    #expect(state.remembered.count == 1 && state.remembered[1]?.source == .us)
}

@Test func recordIdentityAndProvenance() {
    var memory = WindowMemory<Int>()
    _ = memory.focus(1, current: pinyin, sources: sources)
    memory.sourceChanged(.us)
    #expect(memory.remembered[1] == WindowRecord(id: 1, source: .us, origin: .newWindow))
    memory.sourceChanged(pinyin)
    _ = memory.focus(2, current: .us, sources: sources)
    _ = memory.focus(1, current: .us, sources: sources)
    memory.sourceChanged(pinyin)
    #expect(memory.remembered[1] == WindowRecord(id: 1, source: pinyin, origin: .changed))
    _ = memory.focus(nil, current: .us, sources: sources)
    _ = memory.focus(1, current: .us, sources: .init(ids: [.abc], preferred: nil))
    #expect(memory.remembered[1] == WindowRecord(id: 1, source: .abc, origin: .fallback))
    memory.forget(1)
    _ = memory.focus(1, current: .us, sources: sources)
    #expect(memory.remembered[1]?.id == 3)
}

@Test func missingInventoryDoesNotInventWindowMemory() {
    var memory = WindowMemory<Int>()
    _ = memory.focus(1, current: nil, sources: .init(ids: [], preferred: nil))
    memory.sourceChanged(.us)
    #expect(memory.remembered.isEmpty)
}

@Test func focusPlanSurvivesConfirmationButNotFocusLoss() {
    var memory = WindowMemory<Int>()
    _ = memory.focus(1, current: .us, sources: sources)
    #expect(memory.plan?.rule == .newWindow)
    memory.sourceChanged(pinyin)
    #expect(memory.plan?.target == .us)
    _ = memory.focus(nil, current: pinyin, sources: sources)
    #expect(memory.plan == nil)
    _ = memory.focus(1, current: .abc, sources: sources)
    memory.sourceChanged(pinyin)
    #expect(memory.plan?.rule == .remembered)
    #expect(memory.plan?.initial == .abc)
    #expect(memory.plan?.target == pinyin)
    #expect(memory.pending == nil)
    _ = memory.focus(2, current: pinyin, sources: sources)
    _ = memory.focus(1, current: pinyin, sources: .init(ids: [.abc], preferred: nil))
    #expect(memory.plan?.rule == .fallback)
    memory.forget(1)
    #expect(memory.plan == nil)
}
