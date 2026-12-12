#if DEBUG
import SwiftUI

/// Synthetic presentation-only values. Never installed into production provider assembly.
enum ClaudeInterfaceFixture: String, CaseIterable, Identifiable {
    case awaiting, fiveHour, sevenDay, both, resetOnly, stale, invalid, unsupported, unavailable, disabled
    var id: Self { self }

    func state(at now: Date) -> ProviderState {
        switch self {
        case .awaiting:
            return .init(providerID: .claude, status: .notConfigured, snapshot: nil,
                         runtimeAvailability: .unavailable(.awaitingSource))
        case .stale:
            return .init(providerID: .claude, status: .stale, snapshot: nil,
                         runtimeAvailability: .unavailable(.stale))
        case .invalid, .unsupported, .unavailable:
            return .init(providerID: .claude, status: .failed(.refreshFailed), snapshot: nil,
                         runtimeAvailability: .unavailable(self == .invalid ? .invalidData
                            : self == .unsupported ? .unsupportedSchema : .sourceUnavailable))
        case .disabled:
            return .init(providerID: .claude, status: .disabled, snapshot: nil)
        case .fiveHour, .sevenDay, .both, .resetOnly:
            let five = UsageWindow(id: "claude.five-hour", label: "Synthetic", usedPercentage: self == .resetOnly ? nil : 42,
                                   resetAt: now.addingTimeInterval(3_600), duration: .seconds(18_000))
            let seven = UsageWindow(id: "claude.seven-day", label: "Synthetic", usedPercentage: 18,
                                    resetAt: now.addingTimeInterval(86_400), duration: .seconds(604_800))
            return .init(providerID: .claude, status: .available,
                         snapshot: .init(providerID: .claude,
                                         windows: self == .both ? [five, seven] : self == .sevenDay ? [seven] : [five],
                                         capturedAt: now, source: .init(kind: .mock, label: "Synthetic", documentationURL: nil)),
                         runtimeAvailability: .available)
        }
    }
}

#Preview("Claude capability states") {
    let now = Date.now
    ScrollView {
        VStack(spacing: 10) {
            ForEach(ClaudeInterfaceFixture.allCases) { fixture in
                ProviderCardView(state: fixture.state(at: now), usagePresentationMode: .remaining, now: now)
            }
        }.padding()
    }.frame(width: 420, height: 760)
}
#endif
