import Foundation

enum ClaudeProviderError: Error, Equatable, Sendable {
    case noRateLimits
    case sourceUnavailable
    case sourceRemoved
}

extension ClaudeProviderError: ProviderStatusProvidingError {
    var providerStatus: ProviderStatus {
        switch self {
        case .noRateLimits:
            .failed(.usageUnavailable)
        case .sourceUnavailable:
            .failed(.refreshFailed)
        case .sourceRemoved:
            .notConfigured
        }
    }

    var runtimeAvailability: ProviderRuntimeAvailability {
        switch self {
        case .noRateLimits: .unavailable(.awaitingSource)
        case .sourceUnavailable: .unavailable(.providerError)
        case .sourceRemoved: .unavailable(.sourceUnavailable)
        }
    }
}

actor ClaudeProvider: UsageProvider {
    nonisolated let id = ProviderID.claude

    private let reader: any ClaudeUsageSnapshotReading
    private let locale: Locale
    private let now: @Sendable () -> Date
    private var readSequence: UInt64 = 0
    private var hasObservedSource = false

    init(
        reader: any ClaudeUsageSnapshotReading = ClaudeSnapshotReader(),
        locale: Locale = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.reader = reader
        self.locale = locale
        self.now = now
    }

    func runtimeDiagnostic() async -> ProviderRuntimeDiagnostic {
        ProviderRuntimeDiagnostic(
            hostApplication: nil,
            runtimeSource: .localSnapshot,
            runtimeDetected: nil,
            compatibilityStatus: .unverified,
            appServerState: .notApplicable,
            lastFailureCategory: nil
        )
    }

    func fetchUsage() async throws -> ProviderUsageSnapshot {
        readSequence &+= 1
        let sequence = readSequence
        do {
            let snapshot = try await readUsage()
            try Task.checkCancellation()
            guard sequence == readSequence else { throw CancellationError() }
            return snapshot
        } catch {
            // A superseded failure must not invalidate a newer successful source either.
            guard sequence == readSequence else { throw CancellationError() }
            if let error = error as? ClaudeSnapshotReaderError {
                switch error {
                case .invalidSnapshot, .snapshotTooLarge, .unsupportedSchema, .sourceChanged:
                    hasObservedSource = true
                default: break
                }
            }
            if error is ClaudeContractError { hasObservedSource = true }
            if error as? ClaudeSnapshotReaderError == .snapshotNotFound, hasObservedSource {
                throw ClaudeProviderError.sourceRemoved
            }
            throw error
        }
    }

    private func readUsage() async throws -> ProviderUsageSnapshot {
        let document: ClaudeUsageSnapshotDocument
        do {
            let observation = try await reader.readObservation()
            try Task.checkCancellation()
            hasObservedSource = true
            if let generation = observation.generation {
                guard try await reader.currentGeneration() == generation else {
                    throw ClaudeSnapshotReaderError.sourceChanged
                }
                try Task.checkCancellation()
            }
            document = observation.document
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as any ProviderStatusProvidingError {
            throw error
        } catch {
            throw ClaudeProviderError.sourceUnavailable
        }

        guard document.schemaVersion == ClaudeSnapshotReader.supportedSchemaVersion else {
            throw ClaudeSnapshotReaderError.unsupportedSchema(version: document.schemaVersion)
        }
        let validationDate = now()
        let sample = try ClaudeQuotaValidation.sample(
            fiveHour: document.rateLimits.fiveHour, sevenDay: document.rateLimits.sevenDay,
            observedAt: document.capturedAt, version: document.claudeCodeVersion, now: validationDate
        )
        var windows: [UsageWindow] = []

        if let fiveHour = makeUsageWindow(
            id: "claude.five-hour",
            label: AppLocalization.string("5-hour window", locale: locale),
            duration: .seconds(18_000),
            source: sample.fiveHour
        ) {
            windows.append(fiveHour)
        }

        if let sevenDay = makeUsageWindow(
            id: "claude.seven-day",
            label: AppLocalization.string("7-day window", locale: locale),
            duration: .seconds(604_800),
            source: sample.sevenDay
        ) {
            windows.append(sevenDay)
        }

        guard !windows.isEmpty else {
            throw ClaudeProviderError.noRateLimits
        }

        return ProviderUsageSnapshot(
            providerID: .claude,
            windows: windows,
            capturedAt: document.capturedAt,
            source: UsageSource(
                kind: .claudeStatusLineSnapshot,
                label: "Claude Code status-line snapshot",
                documentationURL: URL(string: "https://code.claude.com/docs/en/statusline")
            ),
            validity: sample.isStale(at: validationDate) ? .stale : .unexpired
        )
    }

    private func makeUsageWindow(
        id: String,
        label: String,
        duration: Duration,
        source: ClaudeValidatedQuotaWindow?
    ) -> UsageWindow? {
        guard let source else { return nil }

        let usedPercentage = source.usedPercentage
        let resetAt = source.reset.date

        guard usedPercentage != nil || resetAt != nil else { return nil }

        return UsageWindow(
            id: id,
            label: label,
            usedPercentage: usedPercentage,
            resetAt: resetAt,
            duration: duration
        )
    }
}
