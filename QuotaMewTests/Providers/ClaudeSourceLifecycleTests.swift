import Foundation
import Darwin
import XCTest
@testable import QuotaMew

@MainActor
final class ClaudeSourceLifecycleTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 2_000_000_000)

    func testEnabledWithoutSourceAwaitsSourceWithoutAuthenticationOrQuota() async {
        let reader = LifecycleClaudeReader(.failure(ClaudeSnapshotReaderError.snapshotNotFound))
        let state = await refresh(reader)
        XCTAssertEqual(state.status, .notConfigured)
        XCTAssertEqual(state.runtimeAvailability, .unavailable(.awaitingSource))
        XCTAssertNil(state.snapshot)
        XCTAssertEqual(ProviderID.claude.capabilities.support(for: .quota), .conditional)
    }

    func testDisabledWithoutSourceDoesNotRead() async {
        let reader = LifecycleClaudeReader(.failure(ClaudeSnapshotReaderError.snapshotNotFound))
        let model = makeModel(reader, enabled: false)
        model.start()
        await model.refresh()
        XCTAssertEqual(model.providerStates.first?.status, .disabled)
        XCTAssertNil(model.providerStates.first?.snapshot)
        let reads = await reader.readCount
        XCTAssertEqual(reads, 0)
    }

    func testDisabledWithSourceDoesNotRead() async {
        let reader = LifecycleClaudeReader(.success(document()))
        let model = makeModel(reader, enabled: false)
        model.start()
        await model.refresh()
        let reads = await reader.readCount
        XCTAssertEqual(reads, 0)
        XCTAssertNil(model.providerStates.first?.snapshot)
    }

    func testFiveHourOnlyPublishesNoInventedWeeklyWindow() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(weekly: false))))
        XCTAssertEqual(state.status, .available)
        XCTAssertEqual(state.runtimeAvailability, .available)
        XCTAssertEqual(state.snapshot?.windows.map(\.id), ["claude.five-hour"])
    }

    func testSevenDayOnlyPublishesNoInventedFiveHourWindow() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(fiveHour: false))))
        XCTAssertEqual(state.status, .available)
        XCTAssertEqual(state.snapshot?.windows.map(\.id), ["claude.seven-day"])
    }

    func testBothWindowsPublishIndependently() async {
        let state = await refresh(LifecycleClaudeReader(.success(document())))
        XCTAssertEqual(state.snapshot?.windows.map(\.usedPercentage), [23, 42])
        XCTAssertTrue(state.snapshot?.windows.allSatisfy { $0.resetCycleIdentifier == nil } == true)
    }

    func testNoWindowsDoesNotPublishZeros() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(fiveHour: false, weekly: false))))
        XCTAssertEqual(state.status, .failed(.usageUnavailable))
        XCTAssertNil(state.snapshot)
    }

    func testCaptureAtExactlyFifteenMinutesRemainsWithinM1Boundary() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(age: 900))))
        XCTAssertEqual(state.status, .available)
    }

    func testCaptureOlderThanFifteenMinutesClearsCurrentQuota() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(age: 901))))
        assertStale(state)
    }

    func testExpiredFiveHourInvalidatesWholeCurrentSample() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(fiveHourReset: -1))))
        assertStale(state)
    }

    func testExpiredSevenDayInvalidatesWholeCurrentSample() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(weeklyReset: -1))))
        assertStale(state)
    }

    func testResetAtNowIsExpiredWithoutInferringCompletedReset() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(fiveHourReset: 0))))
        assertStale(state)
    }

    func testRereadDoesNotRenewCaptureTime() async {
        let reader = LifecycleClaudeReader(.success(document(age: 901)))
        let provider = makeProvider(reader)
        let first = try? await provider.fetchUsage()
        let second = try? await provider.fetchUsage()
        XCTAssertEqual(first?.capturedAt, date.addingTimeInterval(-901))
        XCTAssertEqual(first, second)
        XCTAssertEqual(second?.validity, .stale)
        XCTAssertEqual(second?.windows.first?.usedPercentage, 23)
    }

    func testValidReplacementPublishesOnlyNewWindows() async {
        let reader = LifecycleClaudeReader(.success(document()))
        let model = makeModel(reader)
        await model.refresh()
        await reader.replace(.success(document(fiveHour: false, used: 65)))
        await model.refresh()
        XCTAssertEqual(model.providerStates.first?.snapshot?.windows.map(\.id), ["claude.seven-day"])
        XCTAssertEqual(model.providerStates.first?.snapshot?.windows.first?.usedPercentage, 42)
    }

    func testValidThenMalformedClearsCacheAndRecovers() async {
        await assertReplacementRecovery(ClaudeSnapshotReaderError.invalidSnapshot, reason: .invalidData)
    }

    func testValidThenUnsupportedSchemaClearsCacheAndRecovers() async {
        await assertReplacementRecovery(ClaudeSnapshotReaderError.unsupportedSchema(version: 2), reason: .unsupportedSchema)
    }

    func testUnsupportedVersionClearsCacheAndRecovers() async {
        await assertReplacementRecovery(ClaudeContractError.unsupportedVersion, reason: .unsupportedVersion)
    }

    func testPermissionDeniedClearsCacheAndRecoversWithoutRestart() async {
        await assertReplacementRecovery(ClaudeSnapshotReaderError.permissionDenied, reason: .permissionDenied)
    }

    func testUnreadableSourceIsNotLogoutOrNetworkFailure() async {
        await assertReplacementRecovery(ClaudeSnapshotReaderError.snapshotUnreadable, reason: .providerError)
    }

    func testDeletedPreviouslyObservedSourceIsDistinctFromInitialAwaitingSource() async {
        await assertReplacementRecovery(ClaudeSnapshotReaderError.snapshotNotFound, reason: .sourceUnavailable)
    }

    func testMissingThenValidRecoversWithoutRestart() async {
        let reader = LifecycleClaudeReader(.failure(ClaudeSnapshotReaderError.snapshotNotFound))
        let model = makeModel(reader)
        await model.refresh()
        await reader.replace(.success(document()))
        await model.refresh()
        XCTAssertEqual(model.providerStates.first?.status, .available)
        XCTAssertNotNil(model.providerStates.first?.snapshot)
    }

    func testStaleThenFreshRecoversWithoutRestart() async {
        let reader = LifecycleClaudeReader(.success(document(age: 901)))
        let model = makeModel(reader)
        await model.refresh()
        assertStale(model.providerStates[0])
        await reader.replace(.success(document()))
        await model.refresh()
        XCTAssertEqual(model.providerStates.first?.status, .available)
    }

    func testInvalidThenValidRecoversWithoutRestart() async {
        let reader = LifecycleClaudeReader(.failure(ClaudeSnapshotReaderError.invalidSnapshot))
        let model = makeModel(reader)
        await model.refresh()
        await reader.replace(.success(document()))
        await model.refresh()
        XCTAssertEqual(model.providerStates.first?.status, .available)
    }

    func testOldReadCannotOverwriteNewGeneration() async throws {
        let reader = LifecycleClaudeReader(.success(document(used: 23)), hasGeneration: true, blocksFirstRead: true)
        let provider = makeProvider(reader)
        let old = Task { try await provider.fetchUsage() }
        await reader.waitForReads(1)
        await reader.replace(.success(document(used: 65)))
        let newer = try await provider.fetchUsage()
        await reader.releaseFirstRead()
        do { _ = try await old.value; XCTFail("Superseded read must not publish") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(newer.windows.first?.usedPercentage, 65)
    }

    func testOldFailureCannotInvalidateNewSuccessfulGeneration() async throws {
        let reader = LifecycleClaudeReader(.failure(ClaudeSnapshotReaderError.invalidSnapshot), hasGeneration: true, blocksFirstRead: true)
        let provider = makeProvider(reader)
        let old = Task { try await provider.fetchUsage() }
        await reader.waitForReads(1)
        await reader.replace(.success(document(used: 65)))
        let newer = try await provider.fetchUsage()
        await reader.releaseFirstRead()
        do { _ = try await old.value; XCTFail("Superseded failure must be discarded") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(newer.validity, .unexpired)
    }

    func testPathGenerationMismatchRejectsPinnedOldObservation() async {
        let reader = LifecycleClaudeReader(.success(document()), hasGeneration: true, blocksFirstRead: true)
        let task = Task { await UsageService(providers: [makeProvider(reader)]).refresh() }
        await reader.waitForReads(1)
        await reader.replace(.success(document(used: 65)))
        await reader.releaseFirstRead()
        let states = await task.value
        XCTAssertEqual(states.first?.runtimeAvailability, .unavailable(.sourceUnavailable))
        XCTAssertNil(states.first?.snapshot)
    }

    func testCancellationDiscardsLateReadAndCoordinatorDrainsOwnedTask() async {
        let reader = LifecycleClaudeReader(.success(document()), blocksFirstRead: true)
        let coordinator = RefreshCoordinator(usageService: UsageService(providers: [makeProvider(reader)]))
        let task = Task { await coordinator.refresh() }
        await reader.waitForReads(1)
        await coordinator.cancel()
        await reader.releaseFirstRead()
        let states = await task.value
        XCTAssertTrue(states.isEmpty)
        await reader.replace(.success(document(used: 65)))
        let recovered = await coordinator.refresh()
        XCTAssertEqual(recovered.first?.snapshot?.windows.first?.usedPercentage, 65)
    }

    func testSharedApplicationScheduleUsesSourceExpiryAndDisableCancelsIt() async {
        let reader = LifecycleClaudeReader(.success(document(fiveHourReset: 60)))
        let sleeper = LifecycleClaudeSleeper()
        let date = date
        let model = AppModel(providerIDs: [.claude],
            refreshCoordinator: RefreshCoordinator(usageService: UsageService(providers: [makeProvider(reader)])),
            notificationService: LifecycleClaudeNotifications(), refreshSleeper: sleeper,
            now: { date }, observesLifecycle: false)
        await model.refresh()
        let delay = await sleeper.waitForDuration()
        XCTAssertEqual(delay, 60)
        model.applyProviderEligibilityChange(.claude, isEnabled: false)
        await sleeper.waitForCancellation()
        let reads = await reader.readCount
        XCTAssertEqual(reads, 1)
        XCTAssertNil(model.providerStates.first?.snapshot)
    }

    func testClaudeStalePresentationUsesLocalizedSourceStateAndNoCurrentWindows() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(age: 901))))
        for locale in [Locale(identifier: "en"), Locale(identifier: "zh-Hant")] {
            let presentation = ProviderStatePresentation(state: state, now: date, locale: locale)
            XCTAssertEqual(presentation.kind, .stale)
            XCTAssertEqual(presentation.badgeLabel, AppLocalization.string("Out of date", locale: locale))
            XCTAssertEqual(presentation.supportLabel, AppLocalization.string("Experimental / Unverified", locale: locale))
            XCTAssertTrue(ProviderWindowsPresentation(state: state, now: date).regularWindows.isEmpty)
        }
    }

    func testInvalidNewGenerationAlsoFencesOlderRead() async {
        let reader = LifecycleClaudeReader(.success(document()), hasGeneration: true, blocksFirstRead: true)
        let provider = makeProvider(reader)
        let task = Task { try? await provider.fetchUsage() }
        await reader.waitForReads(1)
        await reader.replace(.failure(ClaudeSnapshotReaderError.invalidSnapshot))
        let states = await UsageService(providers: [provider]).refresh()
        await reader.releaseFirstRead()
        let old = await task.value
        XCTAssertNil(old)
        XCTAssertEqual(states.first?.runtimeAvailability, .unavailable(.invalidData))
    }

    func testDisableClearsPublicationAndLateReadCannotRepublish() async {
        let reader = LifecycleClaudeReader(.success(document()), blocksFirstRead: true)
        let model = makeModel(reader)
        let refresh = Task { await model.refresh() }
        await reader.waitForReads(1)
        model.applyProviderEligibilityChange(.claude, isEnabled: false)
        XCTAssertNil(model.providerStates.first?.snapshot)
        await reader.releaseFirstRead()
        await refresh.value
        XCTAssertEqual(model.providerStates.first?.status, .disabled)
        XCTAssertNil(model.providerStates.first?.snapshot)
        XCTAssertFalse(model.isRefreshing)
    }

    func testDisableReenableRejectsLateOldResultAndRequiresNewRead() async {
        let reader = LifecycleClaudeReader(.success(document(used: 23)), blocksFirstRead: true)
        let model = makeModel(reader)
        let refresh = Task { await model.refresh() }
        await reader.waitForReads(1)
        model.applyProviderEligibilityChange(.claude, isEnabled: false)
        model.applyProviderEligibilityChange(.claude, isEnabled: true)
        XCTAssertEqual(model.providerStates.first?.status, .loading)
        XCTAssertNil(model.providerStates.first?.snapshot)
        await reader.replace(.success(document(used: 65)))
        model.refreshAfterProviderEnablement(.claude)
        await reader.releaseFirstRead()
        await refresh.value
        await reader.waitForReads(2)
        await waitForIdle(model)
        XCTAssertEqual(model.providerStates.first?.snapshot?.windows.first?.usedPercentage, 65)
        let reads = await reader.readCount
        XCTAssertEqual(reads, 2)
    }

    func testReenableStaleSourceDoesNotTrustFormerMemoryOrRenewAge() async {
        let reader = LifecycleClaudeReader(.success(document()))
        let model = makeModel(reader)
        await model.refresh()
        model.applyProviderEligibilityChange(.claude, isEnabled: false)
        XCTAssertNil(model.providerStates.first?.snapshot)
        await reader.replace(.success(document(age: 901)))
        model.applyProviderEligibilityChange(.claude, isEnabled: true)
        XCTAssertNil(model.providerStates.first?.snapshot)
        await model.refresh()
        assertStale(model.providerStates[0])
    }

    func testStartupFreshStaleInvalidAndMissingSources() async {
        let inputs: [(Result<ClaudeUsageSnapshotDocument, Error>, ProviderStatus)] = [
            (.success(document()), .available),
            (.success(document(age: 901)), .stale),
            (.failure(ClaudeSnapshotReaderError.invalidSnapshot), .failed(.refreshFailed)),
            (.failure(ClaudeSnapshotReaderError.snapshotNotFound), .notConfigured)
        ]
        for (input, expected) in inputs {
            let reader = LifecycleClaudeReader(input)
            let model = makeModel(reader)
            model.start()
            await model.refresh()
            XCTAssertEqual(model.providerStates.first?.status, expected)
            if expected != .available { XCTAssertNil(model.providerStates.first?.snapshot) }
        }
    }

    func testRepeatedRefreshRequestsRemainCoalesced() async {
        let reader = LifecycleClaudeReader(.success(document()), blocksFirstRead: true)
        let coordinator = RefreshCoordinator(usageService: UsageService(providers: [makeProvider(reader)]))
        let first = Task { await coordinator.refresh() }
        await reader.waitForReads(1)
        let second = Task { await coordinator.refresh() }
        await reader.releaseFirstRead()
        let a = await first.value
        let b = await second.value
        XCTAssertEqual(a, b)
        // AppModel's synchronous request coalescing is covered independently below.
        let modelReader = LifecycleClaudeReader(.success(document()), blocksFirstRead: true)
        let model = makeModel(modelReader)
        let refresh = Task { await model.refresh() }
        await modelReader.waitForReads(1)
        for _ in 0..<20 { model.refreshManually() }
        await modelReader.releaseFirstRead()
        await refresh.value
        let reads = await modelReader.readCount
        XCTAssertEqual(reads, 1)
    }

    func testGenerationHasNoAccountIdentityAndNotificationsActivityInsightsReserveRemainGated() async throws {
        let reader = LifecycleClaudeReader(.success(document()), hasGeneration: true)
        let provider = makeProvider(reader)
        let a = try await provider.fetchUsage()
        await reader.replace(.success(document(used: 0)))
        let b = try await provider.fetchUsage()
        XCTAssertEqual(a.capturedAt, b.capturedAt)
        let sample = try ClaudeQuotaValidation.sample(fiveHour: document().rateLimits.fiveHour, sevenDay: nil,
            observedAt: date, version: "2.1.246", now: date)
        XCTAssertEqual(sample.provenance.accountContinuity, .unknown)
        XCTAssertEqual(sample.availability(for: .resetNotifications, at: date), .unavailable(.continuityUnknown))
        XCTAssertTrue(b.windows.allSatisfy { $0.resetCycleIdentifier == nil })
        for capability in [ProviderCapability.resetNotifications, .accountActivity, .activityInsights, .reserveBucket] {
            XCTAssertEqual(ProviderID.claude.capabilities.support(for: capability), .unsupported)
        }
    }

    func testExpiryProjectionClearsOnlyClaudeAndNeverReconstructsQuota() async {
        let state = await refresh(LifecycleClaudeReader(.success(document(fiveHourReset: 60))))
        let expired = state.currentPublication(at: date.addingTimeInterval(60))
        assertStale(expired)
        XCTAssertEqual(state.snapshot?.windows.first?.usedPercentage, 23)
        let codex = ProviderState(providerID: .codex, status: .available, snapshot: state.snapshot)
        XCTAssertEqual(codex.currentPublication(at: date.addingTimeInterval(901)), codex)
        let menu = MenuBarPresentation(providerStates: [state], persistedPinnedProviderRawValue: "claude",
            displayStyle: .overview, quotaSelection: .weekly, mode: .remaining,
            now: date.addingTimeInterval(60))
        XCTAssertEqual(menu.availability, .unavailable)
        XCTAssertTrue(menu.metrics.allSatisfy { $0.usage == nil })
        XCTAssertTrue(ProviderWindowsPresentation(state: state, now: date.addingTimeInterval(60)).regularWindows.isEmpty)
    }

    func testRealDirectoryRemovalAndInvalidReplacementRecoverWithoutBridgeActivation() async throws {
        let directory = URL(fileURLWithPath: "/private/tmp/quotamew-m3-\(UUID().uuidString)")
        let file = directory.appendingPathComponent("usage-v1.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(document()).write(to: file, options: .atomic)
        let date = date
        let provider = ClaudeProvider(reader: ClaudeSnapshotReader(fileURL: file), now: { date })
        let service = UsageService(providers: [provider])
        var states = await service.refresh()
        XCTAssertEqual(states.first?.status, .available)
        try Data("malformed".utf8).write(to: file, options: .atomic)
        states = await service.refresh()
        XCTAssertEqual(states.first?.runtimeAvailability, .unavailable(.invalidData))
        XCTAssertNil(states.first?.snapshot)
        try FileManager.default.removeItem(at: directory)
        states = await service.refresh()
        XCTAssertEqual(states.first?.runtimeAvailability, .unavailable(.sourceUnavailable))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        try encoder.encode(document(used: 65)).write(to: file, options: .atomic)
        states = await service.refresh()
        XCTAssertEqual(states.first?.snapshot?.windows.first?.usedPercentage, 65)
    }

    private func document(fiveHour: Bool = true, weekly: Bool = true, age: TimeInterval = 0,
                          fiveHourReset: TimeInterval = 3_600, weeklyReset: TimeInterval = 604_800,
                          used: Double = 23) -> ClaudeUsageSnapshotDocument {
        .init(schemaVersion: 1, capturedAt: date.addingTimeInterval(-age), claudeCodeVersion: "2.1.246",
              rateLimits: .init(fiveHour: fiveHour ? .init(usedPercentage: used, resetsAt: date.timeIntervalSince1970 + fiveHourReset) : nil,
                                sevenDay: weekly ? .init(usedPercentage: 42, resetsAt: date.timeIntervalSince1970 + weeklyReset) : nil))
    }

    private func makeProvider(_ reader: LifecycleClaudeReader) -> ClaudeProvider {
        let date = date
        return ClaudeProvider(reader: reader, locale: Locale(identifier: "en"), now: { date })
    }

    private func refresh(_ reader: LifecycleClaudeReader) async -> ProviderState {
        await UsageService(providers: [makeProvider(reader)]).refresh()[0]
    }

    private func makeModel(_ reader: LifecycleClaudeReader, enabled: Bool = true) -> AppModel {
        let date = date
        return AppModel(providerIDs: [.claude], enabledProviderIDs: enabled ? [.claude] : [],
            refreshCoordinator: RefreshCoordinator(usageService: UsageService(providers: [makeProvider(reader)])),
            notificationService: LifecycleClaudeNotifications(), now: { date }, observesLifecycle: false)
    }

    private func assertStale(_ state: ProviderState, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(state.status, .stale, file: file, line: line)
        XCTAssertEqual(state.runtimeAvailability, .unavailable(.stale), file: file, line: line)
        XCTAssertNil(state.snapshot, file: file, line: line)
    }

    private func assertReplacementRecovery(_ error: any Error, reason: ProviderRuntimeUnavailableReason) async {
        let reader = LifecycleClaudeReader(.success(document()))
        let model = makeModel(reader)
        await model.refresh()
        XCTAssertNotNil(model.providerStates.first?.snapshot)
        await reader.replace(.failure(error))
        await model.refresh()
        XCTAssertNil(model.providerStates.first?.snapshot)
        XCTAssertEqual(model.providerStates.first?.runtimeAvailability, .unavailable(reason))
        await reader.replace(.success(document(used: 65)))
        await model.refresh()
        XCTAssertEqual(model.providerStates.first?.status, .available)
        XCTAssertEqual(model.providerStates.first?.snapshot?.windows.first?.usedPercentage, 65)
    }

    private func waitForIdle(_ model: AppModel) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while model.isRefreshing && ContinuousClock.now < deadline { await Task.yield() }
        XCTAssertFalse(model.isRefreshing)
    }
}

private actor LifecycleClaudeReader: ClaudeUsageSnapshotReading {
    private var result: Result<ClaudeUsageSnapshotDocument, Error>
    private let blocksFirstRead: Bool
    private let hasGeneration: Bool
    private var generationIndex: UInt64 = 1
    private var blocked: CheckedContinuation<Void, Never>?
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var readCount = 0

    init(_ result: Result<ClaudeUsageSnapshotDocument, Error>, hasGeneration: Bool = false, blocksFirstRead: Bool = false) {
        self.result = result
        self.hasGeneration = hasGeneration
        self.blocksFirstRead = blocksFirstRead
    }

    func replace(_ result: Result<ClaudeUsageSnapshotDocument, Error>) {
        self.result = result
        generationIndex += 1
    }

    func readSnapshot() async throws -> ClaudeUsageSnapshotDocument { try await readObservation().document }

    func readObservation() async throws -> ClaudeSnapshotObservation {
        readCount += 1
        let input = result
        let generation = currentMarker()
        if readCount == 1 && blocksFirstRead {
            await withCheckedContinuation { continuation in
                blocked = continuation
                resumeWaiters()
            }
        } else { resumeWaiters() }
        return try .init(document: input.get(), generation: generation)
    }

    func currentGeneration() async throws -> ClaudeSnapshotGeneration? { currentMarker() }

    private func currentMarker() -> ClaudeSnapshotGeneration? {
        guard hasGeneration else { return nil }
        var metadata = stat()
        metadata.st_ino = generationIndex
        return .init(metadata)
    }

    func waitForReads(_ count: Int) async {
        guard readCount < count else { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }

    func releaseFirstRead() { blocked?.resume(); blocked = nil }

    private func resumeWaiters() {
        let ready = waiters.filter { $0.0 <= readCount }
        waiters.removeAll { $0.0 <= readCount }
        ready.forEach { $0.1.resume() }
    }
}

@MainActor
private final class LifecycleClaudeNotifications: NotificationServicing {
    func evaluate(_ providerStates: [ProviderState], now: Date) async {}
    #if DEBUG
    func sendTestNotification() async throws {}
    #endif
}

private actor LifecycleClaudeSleeper: RefreshSleeping {
    private var seconds: Double?
    private var isCancelled = false
    private var durationWaiter: CheckedContinuation<Double, Never>?
    private var cancellationWaiter: CheckedContinuation<Void, Never>?

    func sleep(for duration: Duration) async throws {
        let components = duration.components
        let seconds = Double(components.seconds) + Double(components.attoseconds) / 1e18
        self.seconds = seconds
        durationWaiter?.resume(returning: seconds)
        durationWaiter = nil
        do { try await ContinuousClock().sleep(for: .seconds(86_400)) }
        catch {
            isCancelled = true
            cancellationWaiter?.resume()
            cancellationWaiter = nil
            throw error
        }
    }

    func waitForDuration() async -> Double {
        if let seconds { return seconds }
        return await withCheckedContinuation { durationWaiter = $0 }
    }

    func waitForCancellation() async {
        guard !isCancelled else { return }
        await withCheckedContinuation { cancellationWaiter = $0 }
    }
}
