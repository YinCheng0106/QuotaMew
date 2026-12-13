import AppKit
import Darwin
import Foundation

protocol CodexRateLimitsReading: Sendable {
    func readRateLimits() async throws -> CodexRateLimitsResult
}

protocol CodexRuntimeDiagnosticReading: Sendable {
    func runtimeDiagnostic() async -> ProviderRuntimeDiagnostic
}

enum CodexAppServerError: Error, Equatable, Sendable {
    case executableNotFound
    case launchFailed
    case timeout
    case responseTooLarge
    case invalidResponse
    case serverError(code: Int?)
    case noResponse
    case requestCapacityExceeded
}

extension CodexAppServerError: ProviderStatusProvidingError {
    var providerStatus: ProviderStatus {
        switch self {
        case .executableNotFound:
            .notInstalled
        case .launchFailed:
            .failed(.runtimeLaunchFailed)
        case .timeout, .responseTooLarge, .invalidResponse, .serverError, .noResponse, .requestCapacityExceeded:
            .failed(.refreshFailed)
        }
    }
}

actor CodexAppServerClient: CodexRateLimitsReading, CodexRuntimeDiagnosticReading {
    private static let initializeRequestID = 1
    private static let firstRequestID = 2
    // Bounded caller interests, including active and queued coalesced batches.
    static let maximumRequestWaiters = 128

    private let executableURL: URL?
    private let locator: CodexExecutableLocator?
    private let arguments: [String]
    private let timeout: Duration
    private let activityTimeout: Duration
    private let maximumResponseBytes: Int
    private let lifecycle: CodexConnectionLifecycle
    private let activityInvalidation = CodexActivityInvalidationRelay()

    private struct RequestBatch {
        let generation: UInt64
        let method: CodexRequestMethod
        var waiters: [UUID: CheckedContinuation<CodexTransportResult, Error>]
        var task: Task<Void, Never>?
    }

    private var nextRequestID = firstRequestID
    private var connectionGeneration: UInt64 = 0
    private var connectionID: UUID?
    private var continuityBarrier: Task<Void, Never>?
    private var nextRequestGeneration: UInt64 = 1
    private var activeRequest: RequestBatch?
    private var pendingQuota: RequestBatch?
    private var pendingActivity: RequestBatch?
    private var isShutdown = false
    private var hasStartedAppServerProcess = false
    private var lastRequestSucceeded = false
    private var lastFailureCategory: DiagnosticFailureCategory?

    nonisolated func setActivityInvalidationHandler(_ handler: @escaping @Sendable () async -> Void) {
        activityInvalidation.set(handler)
    }

    func currentConnectionGeneration() -> UInt64 { connectionGeneration }

    init(
        executableURL: URL,
        arguments: [String] = ["app-server"],
        timeout: Duration = .seconds(5),
        activityTimeout: Duration = .seconds(2),
        maximumResponseBytes: Int = 1_048_576,
        notificationCenter: NotificationCenter = .default
    ) {
        self.executableURL = executableURL
        self.locator = nil
        self.arguments = arguments
        self.timeout = timeout
        self.activityTimeout = activityTimeout
        self.maximumResponseBytes = max(maximumResponseBytes, 1)
        self.lifecycle = CodexConnectionLifecycle(notificationCenter: notificationCenter)
    }

    init(
        locator: CodexExecutableLocator,
        timeout: Duration = .seconds(5),
        activityTimeout: Duration = .seconds(2),
        maximumResponseBytes: Int = 1_048_576,
        notificationCenter: NotificationCenter = .default
    ) {
        self.executableURL = nil
        self.locator = locator
        self.arguments = ["app-server"]
        self.timeout = timeout
        self.activityTimeout = activityTimeout
        self.maximumResponseBytes = max(maximumResponseBytes, 1)
        self.lifecycle = CodexConnectionLifecycle(notificationCenter: notificationCenter)
    }

    func readRateLimits() async throws -> CodexRateLimitsResult {
        do {
            guard case .rateLimits(let result) = try await request(.rateLimits) else {
                throw CodexAppServerError.invalidResponse
            }
            lastRequestSucceeded = true
            lastFailureCategory = nil
            return result
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            lastRequestSucceeded = false
            lastFailureCategory = Self.failureCategory(for: error)
            throw error
        }
    }

    // Activity mapping lives in the adapter, outside the transport.
    // Activity may reuse a healthy quota connection, but never launches/reconnects one.
    func readAccountUsageTransport() async throws -> CodexAccountUsageTransportResult {
        guard case .accountUsage(let result) = try await request(.accountUsage) else {
            throw CodexAppServerError.invalidResponse
        }
        return result
    }

    func runtimeDiagnostic() async -> ProviderRuntimeDiagnostic {
        let discovery: CodexRuntimeDiscovery
        if let locator {
            discovery = locator.diagnosticSnapshot()
        } else {
            let isDetected = executableURL.map {
                FileManager.default.isExecutableFile(atPath: $0.path)
            } ?? false
            discovery = CodexRuntimeDiscovery(
                chatGPTApplication: DiagnosticHostApplicationState(
                    application: .chatGPT,
                    isDetected: false,
                    version: nil
                ),
                runtimeSource: isDetected ? .standaloneCodex : .notDetected,
                runtimeDetected: isDetected,
                failureCategory: isDetected ? nil : .runtimeNotDetected
            )
        }

        let isConnected = connectionID != nil && lifecycle.connection?.isHealthy == true
        let appServerState: DiagnosticAppServerState
        if isConnected {
            appServerState = .connected
        } else if lastFailureCategory == .appServerLaunchFailed {
            appServerState = .launchFailed
        } else if hasStartedAppServerProcess {
            appServerState = .disconnected
        } else {
            appServerState = .notStarted
        }

        let compatibilityStatus: DiagnosticCompatibilityStatus
        if lastRequestSucceeded {
            compatibilityStatus = .compatible
        } else if discovery.runtimeDetected {
            compatibilityStatus = .unverified
        } else {
            compatibilityStatus = .unavailable
        }

        return ProviderRuntimeDiagnostic(
            hostApplication: discovery.chatGPTApplication,
            runtimeSource: discovery.runtimeSource,
            runtimeDetected: discovery.runtimeDetected,
            compatibilityStatus: compatibilityStatus,
            appServerState: appServerState,
            lastFailureCategory: lastFailureCategory ?? discovery.failureCategory
        )
    }

    func shutdown() async {
        isShutdown = true
        let task = activeRequest?.task
        task?.cancel()
        for batch in [pendingQuota, pendingActivity] {
            batch?.waiters.values.forEach { $0.resume(throwing: CancellationError()) }
        }
        pendingQuota = nil
        pendingActivity = nil
        if let connection = lifecycle.beginShutdown() {
            connectionID = nil
            beginDisconnect(connection)
        }
        await continuityBarrier?.value
        await task?.value
    }

    private func request(_ method: CodexRequestMethod) async throws -> CodexTransportResult {
        try Task.checkCancellation()
        let waiterID = UUID()
        return try await withTaskCancellationHandler {
            let result: CodexTransportResult = try await withCheckedThrowingContinuation { continuation in
                // No suspension between cancellation check, admission and registration.
                guard !Task.isCancelled, !isShutdown else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                guard waiterCount < Self.maximumRequestWaiters else {
                    continuation.resume(throwing: CodexAppServerError.requestCapacityExceeded)
                    return
                }
                admit(method, waiterID: waiterID, continuation: continuation)
            }
            try Task.checkCancellation()
            return result
        } onCancel: {
            Task { await self.cancelWaiter(waiterID) }
        }
    }

    private var waiterCount: Int {
        (activeRequest?.waiters.count ?? 0) + (pendingQuota?.waiters.count ?? 0)
            + (pendingActivity?.waiters.count ?? 0)
    }

    private func admit(
        _ method: CodexRequestMethod,
        waiterID: UUID,
        continuation: CheckedContinuation<CodexTransportResult, Error>
    ) {
        // Keep quota coalescing. New activity demand waits behind already queued quota.
        if activeRequest?.method == method,
           activeRequest?.task?.isCancelled == false,
           method == .rateLimits || pendingQuota == nil {
            activeRequest?.waiters[waiterID] = continuation
            return
        }
        var batch = method == .rateLimits ? pendingQuota : pendingActivity
        if batch == nil {
            batch = RequestBatch(generation: nextRequestGeneration, method: method, waiters: [:])
            nextRequestGeneration &+= 1
        }
        batch?.waiters[waiterID] = continuation
        if method == .rateLimits { pendingQuota = batch } else { pendingActivity = batch }
        startNextRequest()
    }

    private func startNextRequest() {
        guard activeRequest == nil, !isShutdown else { return }
        if let quota = pendingQuota {
            activeRequest = quota
            pendingQuota = nil
        } else if let activity = pendingActivity {
            activeRequest = activity
            pendingActivity = nil
        } else {
            return
        }
        guard let batch = activeRequest else { return }
        activeRequest?.task = Task {
            let result: Result<CodexTransportResult, Error>
            do { result = .success(try await performRequest(batch.method)) }
            catch { result = .failure(error) }
            await finishRequest(generation: batch.generation, result: result)
        }
    }

    private func finishRequest(generation: UInt64, result: Result<CodexTransportResult, Error>) async {
        await continuityBarrier?.value
        guard let batch = activeRequest, batch.generation == generation else { return }
        // performRequest has cleared correlation and fully awaited any reader/process cleanup.
        activeRequest = nil
        batch.waiters.values.forEach { $0.resume(with: result) }
        startNextRequest()
    }

    private func cancelWaiter(_ id: UUID) {
        if let waiter = activeRequest?.waiters.removeValue(forKey: id) {
            waiter.resume(throwing: CancellationError())
            if activeRequest?.waiters.isEmpty == true { activeRequest?.task?.cancel() }
            // The cancelled worker retains the slot through disconnect/reap/reader completion.
        } else if let waiter = pendingQuota?.waiters.removeValue(forKey: id) {
            waiter.resume(throwing: CancellationError())
            if pendingQuota?.waiters.isEmpty == true { pendingQuota = nil }
        } else if let waiter = pendingActivity?.waiters.removeValue(forKey: id) {
            waiter.resume(throwing: CancellationError())
            if pendingActivity?.waiters.isEmpty == true { pendingActivity = nil }
        }
    }

    #if DEBUG
    private(set) var initializedVersion: String?

    // Inject EOF only into this client's own idle pipe. Never locate or signal another process.
    func endIdleInputForTesting() throws {
        guard activeRequest == nil, let connection = lifecycle.connection else {
            throw CodexAppServerError.noResponse
        }
        try connection.endInputForTesting()
    }

    // Admission synchronization for deterministic transport tests; no payload or runtime polling.
    func requestQueueCounts() -> (active: Int, quota: Int, activity: Int) {
        (activeRequest?.waiters.count ?? 0, pendingQuota?.waiters.count ?? 0,
         pendingActivity?.waiters.count ?? 0)
    }
    #endif

    private func performRequest(_ method: CodexRequestMethod) async throws -> CodexTransportResult {
        // A lost connection clears activity before any replacement RPC can begin.
        await continuityBarrier?.value
        try Task.checkCancellation()
        let deadline = ContinuousClock.now.advanced(by: method == .rateLimits ? timeout : activityTimeout)
        let connection: ManagedCodexConnection
        if method == .rateLimits {
            connection = try await healthyConnection(deadline: deadline)
        } else {
            guard let healthy = lifecycle.connection, healthy.isHealthy else {
                throw CodexAppServerError.noResponse
            }
            connection = healthy
        }
        let requestID = nextRequestID
        nextRequestID = nextRequestID == Int.max ? Self.firstRequestID : nextRequestID + 1
        defer { connection.clearExpectedResponse() }

        do {
            try Task.checkCancellation()
            return try await withTaskCancellationHandler {
                try connection.writeRequest(CodexRequest(id: requestID, method: method))
                return try await response(
                    id: requestID, from: connection,
                    timeout: ContinuousClock.now.duration(to: deadline)
                )
            } onCancel: {
                connection.requestStopAsynchronously()
            }
        } catch {
            // A consumed, correlated usage error cannot desynchronize the stream.
            // Quota retains its existing disconnect-on-failure policy.
            if method == .rateLimits || !connection.isHealthy
                || !connection.hasConsumedResponse {
                await disconnect(connection)
            }
            try Task.checkCancellation()
            throw error
        }
    }

    private func healthyConnection(deadline: ContinuousClock.Instant) async throws -> ManagedCodexConnection {
        if let connection = lifecycle.connection, connection.isHealthy {
            #if DEBUG
            RuntimeDiagnostics.shared.codexConnectionBecameHealthy(
                processID: connection.processIdentifier
            )
            #endif
            return connection
        }

        if let staleConnection = lifecycle.takeConnection() {
            connectionID = nil
            beginDisconnect(staleConnection)
            await continuityBarrier?.value
        }
        try Task.checkCancellation()

        guard let executableURL = locator?.locate() ?? executableURL,
              FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw CodexAppServerError.executableNotFound
        }

        let process = Process()
        let standardInput = Pipe()
        let standardOutput = Pipe()

        process.executableURL = executableURL
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: "/", isDirectory: true)
        process.standardInput = standardInput
        process.standardOutput = standardOutput
        // Never buffer provider stderr in QuotaMew.
        process.standardError = FileHandle.nullDevice

        let newConnectionID = UUID()
        let connection: ManagedCodexConnection
        do {
            connection = try lifecycle.launch {
                // A child can close stdin while still alive. Keep EPIPE local to this pipe.
                guard fcntl(standardInput.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0
                else { throw CodexAppServerError.launchFailed }
                try process.run()
                return ManagedCodexConnection(
                    process: process,
                    input: standardInput.fileHandleForWriting,
                    output: standardOutput.fileHandleForReading,
                    maximumResponseBytes: maximumResponseBytes,
                    onReaderFinished: { [weak self] in
                        Task { await self?.readerFinished(connectionID: newConnectionID) }
                    }
                )
            }
            hasStartedAppServerProcess = true
        } catch {
            try? standardInput.fileHandleForWriting.close()
            try? standardOutput.fileHandleForReading.close()
            process.standardInput = nil
            process.standardOutput = nil
            if error is CancellationError { throw CancellationError() }
            throw CodexAppServerError.launchFailed
        }
        #if DEBUG
        RuntimeDiagnostics.shared.codexProcessStarted(process.processIdentifier)
        #endif

        do {
            try connection.writeInitialization(id: Self.initializeRequestID)
            let reply = try await response(id: Self.initializeRequestID, from: connection,
                                           timeout: ContinuousClock.now.duration(to: deadline))
            try Task.checkCancellation()
            guard case .initialized(let version) = reply, lifecycle.connection === connection,
                  !isShutdown else { throw CodexAppServerError.noResponse }
            try connection.acknowledgeInitialization()
            connectionID = newConnectionID
            connectionGeneration &+= 1
            #if DEBUG
            initializedVersion = version
            RuntimeDiagnostics.shared.codexConnectionBecameHealthy(
                processID: connection.processIdentifier
            )
            #endif
            return connection
        } catch {
            await disconnect(connection)
            throw error
        }
    }

    private func response(
        id: Int,
        from connection: ManagedCodexConnection,
        timeout: Duration
    ) async throws -> CodexTransportResult {
        return try await withThrowingTaskGroup(of: CodexTransportResult.self) { group in
            defer { group.cancelAll() }
            group.addTask {
                try await connection.response(for: id)
            }

            group.addTask {
                try await Task.sleep(for: timeout)
                connection.markTimedOutAndRequestStop()
                throw CodexAppServerError.timeout
            }

            guard let result = try await group.next() else {
                throw CodexAppServerError.noResponse
            }

            group.cancelAll()
            return result
        }
    }

    private func disconnect(_ connection: ManagedCodexConnection) async {
        if lifecycle.remove(connection) {
            connectionID = nil
            beginDisconnect(connection)
        }
        await continuityBarrier?.value
    }

    private func readerFinished(connectionID finishedID: UUID) async {
        guard connectionID == finishedID, let connection = lifecycle.takeConnection() else { return }
        connectionID = nil
        beginDisconnect(connection)
        await continuityBarrier?.value
    }

    private func beginDisconnect(_ connection: ManagedCodexConnection) {
        #if DEBUG
        initializedVersion = nil
        #endif
        connectionGeneration &+= 1
        let handler = activityInvalidation.handler
        // Publish the barrier before yielding the actor. An idle EOF can race both
        // shutdown and a replacement request, even if no RPC is active.
        continuityBarrier = Task { [lifecycle] in
            async let stopped: Void = connection.stop()
            if let handler { await handler() }
            await stopped
            lifecycle.didStop(connection)
        }
    }

    private static func failureCategory(for error: Error) -> DiagnosticFailureCategory? {
        guard let error = error as? CodexAppServerError else { return .refreshFailed }
        switch error {
        case .executableNotFound:
            return .runtimeNotDetected
        case .launchFailed:
            return .appServerLaunchFailed
        case .timeout, .noResponse:
            return .appServerConnectionFailed
        case .responseTooLarge, .invalidResponse, .serverError, .requestCapacityExceeded:
            return .rpcUnavailable
        }
    }
}

private final class CodexActivityInvalidationRelay: @unchecked Sendable {
    private let lock = NSLock()
    private var callback: (@Sendable () async -> Void)?

    var handler: (@Sendable () async -> Void)? { lock.withLock { callback } }

    func set(_ handler: @escaping @Sendable () async -> Void) {
        lock.withLock { callback = handler }
    }
}

private enum CodexRequestMethod: String, Encodable, Sendable {
    case initialize
    case rateLimits = "account/rateLimits/read"
    case accountUsage = "account/usage/read"
}

private struct CodexRequest: Encodable, Sendable {
    let id: Int
    let method: CodexRequestMethod
}

private enum CodexTransportResult: Sendable {
    case initialized(String?)
    case rateLimits(CodexRateLimitsResult)
    case accountUsage(CodexAccountUsageTransportResult)
}

private struct CodexInitialization: Decodable {
    let userAgent: String

    // Never retain or emit the host description or an unvalidated version.
    var version: String? {
        #if DEBUG
        guard let product = userAgent.split(separator: " ", maxSplits: 1).first,
              let suffix = product.split(separator: "/", maxSplits: 1).last,
              suffix.wholeMatch(of: /[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}/) != nil else { return nil }
        return String(suffix)
        #else
        return nil
        #endif
    }
}

private struct CodexResponseHeader: Decodable {
    let id: Int?
}

private struct CodexResponsePayload<Value: Decodable>: Decodable {
    let result: Value?
    let error: CodexAppServerResponseError?

    private enum CodingKeys: String, CodingKey { case result, error }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        error = try container.decodeIfPresent(CodexAppServerResponseError.self, forKey: .error)
        result = error == nil ? try container.decodeIfPresent(Value.self, forKey: .result) : nil
    }
}

private struct CodexAppServerEnvelope: Sendable {
    let id: Int
    let result: Result<CodexTransportResult, CodexAppServerError>
}

private struct CodexAppServerResponseError: Decodable, Sendable {
    let code: Int?
}

private final class CodexConnectionLifecycle: @unchecked Sendable {
    private let lock = NSLock()
    private let notificationCenter: NotificationCenter
    private var currentConnection: ManagedCodexConnection?
    private var retiring: ManagedCodexConnection?
    private var terminationObserver: NSObjectProtocol?
    private var isShutdown = false

    init(notificationCenter: NotificationCenter = .default) {
        self.notificationCenter = notificationCenter
        terminationObserver = notificationCenter.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.shutdownSynchronously()
        }
    }

    deinit {
        if let terminationObserver {
            notificationCenter.removeObserver(terminationObserver)
        }
        shutdownSynchronously()
    }

    var connection: ManagedCodexConnection? {
        lock.withLock { currentConnection }
    }

    // Publish the process before termination can observe the gap after process.run().
    // Do not perform RPC writes or wait for shutdown under this lock.
    func launch(_ create: () throws -> ManagedCodexConnection) throws -> ManagedCodexConnection {
        try lock.withLock {
            // A delayed OS reap must not allow two children to overlap.
            guard !isShutdown else { throw CancellationError() }
            if let retiring, retiring.finishedAwaitingReap { clearIfReaped(retiring) }
            // A blocked replacement is a provider failure, not cancellation of all providers.
            guard currentConnection == nil, retiring == nil else { throw CodexAppServerError.noResponse }
            let connection = try create()
            currentConnection = connection
            return connection
        }
    }

    func remove(_ connection: ManagedCodexConnection) -> Bool {
        lock.withLock {
            guard currentConnection === connection else { return false }
            retiring = connection
            currentConnection = nil
            return true
        }
    }

    func takeConnection() -> ManagedCodexConnection? {
        lock.withLock { retireCurrent() }
    }

    private func retireCurrent() -> ManagedCodexConnection? {
        guard let currentConnection else { return nil }
        retiring = currentConnection
        self.currentConnection = nil
        return currentConnection
    }

    func didStop(_ connection: ManagedCodexConnection) {
        lock.withLock { clearIfReaped(connection) }
    }

    private func clearIfReaped(_ connection: ManagedCodexConnection) {
        guard retiring === connection, !connection.childStillExists else { return }
        #if DEBUG
        RuntimeDiagnostics.shared.codexProcessStopped(connection.processIdentifier)
        #endif
        retiring = nil
    }

    func beginShutdown() -> ManagedCodexConnection? {
        lock.withLock {
            isShutdown = true
            return retireCurrent()
        }
    }

    private func shutdownSynchronously() {
        let connection = lock.withLock {
            isShutdown = true
            return retireCurrent() ?? retiring
        }
        connection?.stopForApplicationTermination()
        if let connection { didStop(connection) }
    }
}

private final class ExpectedCodexResponse: @unchecked Sendable {
    private let lock = NSLock()
    private var request: CodexRequest?
    private var consumed = false

    func set(_ request: CodexRequest?) {
        lock.withLock {
            self.request = request
            consumed = false
        }
    }

    // Claim exactly once so duplicate responses cannot replace the one-element buffer.
    func consume(_ requestID: Int?) -> CodexRequestMethod? {
        lock.withLock {
            guard let request, requestID == request.id else { return nil }
            self.request = nil
            consumed = true
            return request.method
        }
    }

    var hasConsumedResponse: Bool { lock.withLock { consumed } }
}

private final class ManagedCodexConnection: @unchecked Sendable {
    private let condition = NSLock()
    private let process: Process
    private let input: FileHandle
    private let output: FileHandle
    private let responses: AsyncThrowingStream<CodexAppServerEnvelope, Error>
    private let responseContinuation: AsyncThrowingStream<CodexAppServerEnvelope, Error>.Continuation
    private let expectedResponse = ExpectedCodexResponse()
    private let stdoutTask: Task<Void, Never>

    private let stopQueue = DispatchQueue(label: "dev.quotapulse.codex.stop")
    private var didRequestStop = false
    private var didFinishStop = false
    private var stopWaiters: [CheckedContinuation<Void, Never>] = []
    private var didTimeOut = false

    init(
        process: Process,
        input: FileHandle,
        output: FileHandle,
        maximumResponseBytes: Int,
        onReaderFinished: @escaping @Sendable () -> Void
    ) {
        self.process = process
        self.input = input
        self.output = output

        let channel = AsyncThrowingStream<CodexAppServerEnvelope, Error>.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
        responses = channel.stream
        responseContinuation = channel.continuation

        #if DEBUG
        let readerPID = process.processIdentifier
        RuntimeDiagnostics.shared.codexStdoutReaderStarted(processID: readerPID)
        #endif
        let expectedResponse = expectedResponse
        stdoutTask = Task.detached(priority: .utility) {
            await CodexStdoutReader.run(
                output: output,
                maximumResponseBytes: maximumResponseBytes,
                expectedResponse: expectedResponse,
                continuation: channel.continuation
            )
            #if DEBUG
            RuntimeDiagnostics.shared.codexStdoutReaderStopped(processID: readerPID)
            #endif
            onReaderFinished()
        }
    }

    deinit {
        if !didRequestStop { finishStop() }
    }

    var isHealthy: Bool {
        condition.lock()
        defer { condition.unlock() }
        return !didRequestStop && process.isRunning
    }

    var processIdentifier: pid_t {
        process.processIdentifier
    }

    var finishedAwaitingReap: Bool { condition.withLock { didFinishStop } }

    var childStillExists: Bool {
        let pid = process.processIdentifier
        return process.isRunning && (kill(pid, 0) == 0 || errno != ESRCH)
    }

    func writeInitialization(id: Int) throws {
        struct Initialize: Encodable {
            struct Params: Encodable {
                struct ClientInfo: Encodable {
                    let name = "quota_pulse"
                    let title = "QuotaMew"
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
                }
                let clientInfo = ClientInfo()
            }
            let method = "initialize"
            let id: Int
            let params = Params()
        }
        expectedResponse.set(CodexRequest(id: id, method: .initialize))
        var data = try JSONEncoder().encode(Initialize(id: id))
        data.append(0x0A)
        try write(data)
    }

    func acknowledgeInitialization() throws {
        struct Initialized: Encodable {
            struct Params: Encodable {}
            let method = "initialized"
            let params = Params()
        }
        var data = try JSONEncoder().encode(Initialized())
        data.append(0x0A)
        try write(data)
    }

    #if DEBUG
    func endInputForTesting() throws {
        try condition.withLock {
            guard !didRequestStop else { throw CodexAppServerError.noResponse }
            try input.close()
        }
    }
    #endif

    func writeRequest(_ request: CodexRequest) throws {
        expectedResponse.set(request)
        var data = try JSONEncoder().encode(request)
        data.append(0x0A)
        try write(data)
    }

    var hasConsumedResponse: Bool { expectedResponse.hasConsumedResponse }

    func clearExpectedResponse() { expectedResponse.set(nil) }

    func response(for requestID: Int) async throws -> CodexTransportResult {
        do {
            for try await envelope in responses {
                guard envelope.id == requestID else { continue }

                return try envelope.result.get()
            }
        } catch {
            if timedOut {
                throw CodexAppServerError.timeout
            }
            try Task.checkCancellation()
            throw error
        }

        throw timedOut ? CodexAppServerError.timeout : CodexAppServerError.noResponse
    }

    func markTimedOutAndRequestStop() {
        condition.lock()
        didTimeOut = true
        condition.unlock()
        requestStopAsynchronously()
    }

    // Application termination cannot yield to the actor. Join the dedicated
    // teardown queue even when cancellation or EOF already owns the stop.
    func stopForApplicationTermination() {
        requestStopAsynchronously()
        stopQueue.sync {}
    }

    private func finishStop() {
        #if DEBUG
        RuntimeDiagnostics.shared.codexConnectionStopping(
            processID: process.processIdentifier
        )
        #endif

        responseContinuation.finish(throwing: CancellationError())
        stdoutTask.cancel()
        try? input.close()
        try? output.close()

        if childStillExists {
            process.terminate()
        }

        for _ in 0..<50 {
            guard childStillExists else { break }
            usleep(10_000)
        }
        if childStillExists {
            kill(process.processIdentifier, SIGKILL)
        }
        // waitUntilExit can spin its run loop after a forced exit has already been
        // observed by the kernel. Let Foundation reap, with a bounded join on this queue.
        for _ in 0..<200 {
            guard childStillExists else { break }
            usleep(10_000)
        }

        condition.lock()
        didFinishStop = true
        let waiters = stopWaiters
        stopWaiters.removeAll()
        condition.unlock()
        waiters.forEach { $0.resume() }
    }

    func stop() async {
        requestStopAsynchronously()
        await withCheckedContinuation { continuation in
            let finished = condition.withLock {
                if didFinishStop { return true }
                stopWaiters.append(continuation)
                return false
            }
            if finished { continuation.resume() }
        }
        await stdoutTask.value
    }

    // Enqueue while claiming ownership so a synchronous join cannot overtake it.
    func requestStopAsynchronously() {
        condition.withLock {
            guard !didRequestStop else { return }
            didRequestStop = true
            stopQueue.async { self.finishStop() }
        }
    }

    private var timedOut: Bool {
        condition.lock()
        defer { condition.unlock() }
        return didTimeOut
    }

    private func write(_ data: Data) throws {
        condition.lock()
        defer { condition.unlock() }

        guard !didRequestStop, process.isRunning else {
            throw CodexAppServerError.noResponse
        }

        do {
            try input.write(contentsOf: data)
        } catch let error as CodexAppServerError {
            throw error
        } catch {
            throw CodexAppServerError.noResponse
        }
    }
}

private enum CodexStdoutReader {
    static func run(
        output: FileHandle,
        maximumResponseBytes: Int,
        expectedResponse: ExpectedCodexResponse,
        continuation: AsyncThrowingStream<CodexAppServerEnvelope, Error>.Continuation
    ) async {
        var line = Data()

        do {
            for try await byte in output.bytes {
                try Task.checkCancellation()

                if byte == 0x0A {
                    try yieldResponse(
                        from: line,
                        expectedResponse: expectedResponse,
                        continuation: continuation
                    )
                    line.removeAll(keepingCapacity: false)
                    continue
                }

                guard line.count < maximumResponseBytes else {
                    throw CodexAppServerError.responseTooLarge
                }
                line.append(byte)
            }

            try yieldResponse(
                from: line,
                expectedResponse: expectedResponse,
                continuation: continuation
            )
            continuation.finish()
        } catch is CancellationError {
            continuation.finish(throwing: CancellationError())
        } catch let error as CodexAppServerError {
            continuation.finish(throwing: error)
        } catch {
            continuation.finish(throwing: CodexAppServerError.noResponse)
        }
    }

    private static func yieldResponse(
        from data: Data,
        expectedResponse: ExpectedCodexResponse,
        continuation: AsyncThrowingStream<CodexAppServerEnvelope, Error>.Continuation
    ) throws {
        guard !data.isEmpty else { return }

        let header: CodexResponseHeader
        do {
            header = try JSONDecoder().decode(CodexResponseHeader.self, from: data)
        } catch {
            throw CodexAppServerError.invalidResponse
        }

        guard let id = header.id, let method = expectedResponse.consume(id) else { return }
        let result: Result<CodexTransportResult, CodexAppServerError>
        do {
            switch method {
            case .initialize:
                let initialization = try decodeResult(CodexInitialization.self, from: data)
                guard !initialization.userAgent.isEmpty else { throw CodexAppServerError.invalidResponse }
                result = .success(.initialized(initialization.version))
            case .rateLimits:
                result = .success(.rateLimits(try decodeResult(CodexRateLimitsResult.self, from: data)))
            case .accountUsage:
                result = .success(.accountUsage(try decodeResult(CodexAccountUsageTransportResult.self, from: data)))
            }
        } catch let error as CodexAppServerError {
            result = .failure(error)
        } catch {
            result = .failure(.invalidResponse)
        }
        continuation.yield(CodexAppServerEnvelope(id: id, result: result))
    }

    private static func decodeResult<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        let envelope = try JSONDecoder().decode(CodexResponsePayload<Value>.self, from: data)
        if let error = envelope.error { throw CodexAppServerError.serverError(code: error.code) }
        guard let result = envelope.result else { throw CodexAppServerError.invalidResponse }
        return result
    }
}
