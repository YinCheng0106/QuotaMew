import Foundation

/// Product copy and feature visibility, separate from enablement and current publication.
struct ProviderInterfacePresentation {
    let providerID: ProviderID

    var capabilities: ProviderCapabilities { providerID.capabilities }
    var showsAccountActivity: Bool { capabilities.offers(.accountActivity) }
    var showsInsights: Bool { showsAccountActivity && capabilities.offers(.activityInsights) }
    var showsReserve: Bool { capabilities.offers(.reserveBucket) }
    var showsResetNotifications: Bool { capabilities.offers(.resetNotifications) }

    func supportLabel(locale: Locale) -> String? {
        // Provider verification is branding/release evidence, never inferred from source availability.
        switch providerID {
        case .codex: nil
        case .claude: AppLocalization.string("Experimental / Unverified", locale: locale)
        }
    }

    func quotaSupportDescription(locale: Locale) -> String {
        AppLocalization.string(capabilities.support(for: .quota) == .conditional
            ? "Quota display requires a compatible, up-to-date local source. Enabling the provider does not set up that source."
            : "Quota display is supported.", locale: locale)
    }

    func unsupportedFeaturesDescription(locale: Locale) -> String? {
        guard !showsAccountActivity && !showsInsights && !showsReserve && !showsResetNotifications else { return nil }
        return AppLocalization.string("Account Activity, Activity Insights, Reserve, and reset notifications are not supported yet.", locale: locale)
    }
}
