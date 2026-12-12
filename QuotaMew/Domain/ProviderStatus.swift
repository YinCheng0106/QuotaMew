import Foundation

enum ProviderFailure: Equatable, Sendable {
    case refreshFailed
    case runtimeLaunchFailed
    case usageUnavailable
}

enum ProviderStatus: Equatable, Sendable {
    case loading
    case available
    case disabled
    case stale
    case notConfigured
    case notInstalled
    case unsupportedAuthentication
    case failed(ProviderFailure)
}

struct ProviderState: Identifiable, Equatable, Sendable {
    let providerID: ProviderID
    let status: ProviderStatus
    let snapshot: ProviderUsageSnapshot?
    var runtimeAvailability: ProviderRuntimeAvailability = .unknown

    var id: ProviderID { providerID }

    var lastUpdatedAt: Date? { snapshot?.capturedAt }

    // Claude has no safe account discriminator. Only a currently validated sample
    // can be presented; a local generation never establishes account continuity.
    func currentPublication(at now: Date) -> Self {
        guard providerID == .claude else { return self }
        guard let snapshot else { return self }
        guard status == .available, snapshot.providerID == providerID else {
            return Self(providerID: providerID, status: status, snapshot: nil, runtimeAvailability: runtimeAvailability)
        }
        let age = now.timeIntervalSince(snapshot.capturedAt)
        let expired = snapshot.validity == .stale
            || !age.isFinite || age < -5 * 60 || age > 15 * 60
            || snapshot.windows.contains { $0.resetAt.map { $0 <= now } == true }
        guard !expired else {
            return Self(providerID: providerID, status: .stale, snapshot: nil,
                        runtimeAvailability: .unavailable(.stale))
        }
        return self
    }

    static func loading(
        _ providerID: ProviderID,
        snapshot: ProviderUsageSnapshot? = nil
    ) -> Self {
        Self(providerID: providerID, status: .loading, snapshot: snapshot)
    }
}
