import SwiftUI

/// No setup action: source activation is not available in this product milestone.
struct ProviderCapabilityDetailsView: View {
    @Environment(\.locale) private var locale
    let state: ProviderState
    let isEnabled: Bool
    var now: Date = .now

    var body: some View {
        let policy = ProviderInterfacePresentation(providerID: state.providerID)
        let effectiveState = isEnabled ? state : ProviderState(providerID: state.providerID, status: .disabled, snapshot: nil)
        let presentation = ProviderStatePresentation(state: effectiveState, now: now, locale: locale)
        VStack(alignment: .leading, spacing: 6) {
            if let label = policy.supportLabel(locale: locale) {
                Text(label).fontWeight(.medium)
            }
            Text(policy.quotaSupportDescription(locale: locale))
            Text(presentation.title).fontWeight(.medium)
            if let detail = presentation.detail { Text(detail) }
            if let explanation = policy.unsupportedFeaturesDescription(locale: locale) { Text(explanation) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(state.providerID.displayName)
        .accessibilityValue(accessibilityDescription(presentation: presentation, policy: policy))
    }

    private func accessibilityDescription(presentation: ProviderStatePresentation,
                                          policy: ProviderInterfacePresentation) -> String {
        [policy.supportLabel(locale: locale), policy.quotaSupportDescription(locale: locale),
         presentation.title, presentation.detail, policy.unsupportedFeaturesDescription(locale: locale)]
            .compactMap { $0 }.joined(separator: ". ")
    }
}

struct NotificationCapabilityDescription: View {
    @Environment(\.locale) private var locale

    var body: some View {
        let names = ProviderID.allCases.filter { $0.capabilities.offers(.resetNotifications) }
            .map(\.displayName).joined(separator: ", ")
        Text(AppLocalization.string("Reset notifications apply to: \(names)", locale: locale))
            .font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
