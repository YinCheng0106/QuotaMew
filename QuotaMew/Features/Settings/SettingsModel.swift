import AppKit
import Observation

@MainActor
protocol DiagnosticClipboardWriting: AnyObject {
    func write(_ text: String) -> Bool
}

@MainActor
private final class SystemDiagnosticClipboard: DiagnosticClipboardWriting {
    func write(_ text: String) -> Bool {
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(text, forType: .string)
    }
}

@Observable
@MainActor
final class SettingsModel {
    let store: SettingsStore

    private(set) var isMenuBarItemVisible = false
    private(set) var usagePresentationMode: UsagePresentationMode
    private(set) var menuBarDisplayStyle: MenuBarDisplayStyle
    private(set) var menuBarQuotaSelection: MenuBarQuotaSelection
    /// Retains unknown future provider values while this app version is running.
    private(set) var pinnedProviderRawValue: String?
    private(set) var launchAtLoginStatus: LaunchAtLoginStatus = .disabled
    private(set) var notificationAuthorizationStatus: NotificationAuthorizationStatus = .notDetermined
    private(set) var diagnostics: CompatibilityDiagnosticsSnapshot?
    private(set) var diagnosticsCopyFeedback: String?
    private(set) var isUpdatingLaunchAtLogin = false
    private(set) var launchAtLoginUpdateFailed = false

    private let appModel: AppModel
    private let activityModel: ActivityModel?
    private let notificationService: any NotificationServicing
    private let launchAtLoginController: any LaunchAtLoginControlling
    private let diagnosticClipboard: any DiagnosticClipboardWriting

    init(
        store: SettingsStore,
        appModel: AppModel,
        notificationService: any NotificationServicing,
        activityModel: ActivityModel? = nil,
        launchAtLoginController: any LaunchAtLoginControlling = LaunchAtLoginController(),
        diagnosticClipboard: any DiagnosticClipboardWriting = SystemDiagnosticClipboard()
    ) {
        self.store = store
        usagePresentationMode = store.usagePresentationMode
        menuBarDisplayStyle = store.menuBarDisplayStyle
        menuBarQuotaSelection = store.menuBarQuotaSelection
        pinnedProviderRawValue = store.pinnedProviderRawValue
        self.appModel = appModel
        self.activityModel = activityModel
        self.notificationService = notificationService
        self.launchAtLoginController = launchAtLoginController
        self.diagnosticClipboard = diagnosticClipboard
        refreshLaunchAtLoginStatus()
    }

    func refreshSystemState() async {
        refreshLaunchAtLoginStatus()
        notificationAuthorizationStatus = await notificationService.authorizationStatus()
    }

    var diagnosticStates: [ProviderState] { appModel.providerStates }

    func refreshDiagnostics() async {
        let current = await appModel.compatibilityDiagnostics()
        guard !Task.isCancelled else { return }
        diagnostics = current
    }

    func copyDiagnostics() async {
        let snapshot = await appModel.compatibilityDiagnostics()
        diagnostics = snapshot
        let didCopy = diagnosticClipboard.write(
            CompatibilityDiagnosticsReport.make(from: snapshot)
        )
        diagnosticsCopyFeedback = AppLocalization.string(
            didCopy ? "Diagnostics copied." : "Diagnostics could not be copied."
        )
    }

    func setLaunchAtLoginEnabled(_ enabled: Bool) {
        guard !isUpdatingLaunchAtLogin else { return }
        isUpdatingLaunchAtLogin = true
        launchAtLoginUpdateFailed = false
        defer {
            refreshLaunchAtLoginStatus()
            isUpdatingLaunchAtLogin = false
        }

        do {
            try launchAtLoginController.setEnabled(enabled)
        } catch {
            launchAtLoginUpdateFailed = true
        }
    }

    func setMenuBarItemRequested(_ requested: Bool) {
        store.setMenuBarItemRequested(requested)
    }

    func setUsagePresentationMode(_ mode: UsagePresentationMode) {
        guard usagePresentationMode != mode else { return }
        store.setUsagePresentationMode(mode)
        usagePresentationMode = mode
    }

    func setMenuBarDisplayStyle(_ style: MenuBarDisplayStyle) {
        guard menuBarDisplayStyle != style else { return }
        store.setMenuBarDisplayStyle(style)
        menuBarDisplayStyle = style
    }

    func setMenuBarQuotaSelection(_ selection: MenuBarQuotaSelection) {
        guard menuBarQuotaSelection != selection else { return }
        store.setMenuBarQuotaSelection(selection)
        menuBarQuotaSelection = selection
    }

    func setPinnedProvider(_ providerID: ProviderID?) {
        store.setPinnedProvider(providerID)
        pinnedProviderRawValue = providerID?.rawValue
    }

    var pinnedProviderID: ProviderID? {
        pinnedProviderRawValue.flatMap(ProviderID.init(rawValue:))
    }

    var offersPinnedProviderReserve: Bool {
        if let pinnedProviderID { return pinnedProviderID.capabilities.offers(.reserveBucket) }
        return pinnedProviderRawValue == nil && ProviderID.allCases.contains { $0.capabilities.offers(.reserveBucket) }
    }

    func providerState(for providerID: ProviderID) -> ProviderState? {
        appModel.providerStates.first { $0.providerID == providerID }
    }

    var menuBarPresentation: MenuBarPresentation {
        MenuBarPresentation(
            providerStates: appModel.providerStates,
            persistedPinnedProviderRawValue: pinnedProviderRawValue,
            displayStyle: menuBarDisplayStyle,
            quotaSelection: menuBarQuotaSelection,
            mode: usagePresentationMode
        )
    }

    func menuBarItemVisibilityDidChange(_ isVisible: Bool) {
        guard isMenuBarItemVisible != isVisible else { return }
        isMenuBarItemVisible = isVisible
    }

    func setProvider(
        _ providerID: ProviderID,
        enabled: Bool
    ) {
        guard store.isProviderEnabled(providerID) != enabled else { return }
        notificationService.providerEnablementDidChange(
            providerID,
            isEnabled: enabled
        )
        store.setProvider(providerID, enabled: enabled)
        if providerID == .codex { activityModel?.providerEligibilityDidChange() }
        appModel.applyProviderEligibilityChange(providerID, isEnabled: enabled)

        if enabled {
            appModel.refreshAfterProviderEnablement(providerID)
        }
    }

    func setNotificationsEnabled(_ enabled: Bool) async {
        if enabled {
            await enableNotifications()
            return
        }
        guard store.areNotificationsEnabled else { return }
        store.setNotificationsEnabled(enabled)
        await notificationService.preferencesDidChange()
        notificationAuthorizationStatus = await notificationService.authorizationStatus()
    }

    func enableNotifications() async {
        if !store.areNotificationsEnabled {
            store.setNotificationsEnabled(true)
            await notificationService.preferencesDidChange()
        }
        notificationAuthorizationStatus = await notificationService.requestAuthorization()
    }

    func completeOnboarding() {
        store.setOnboardingState(.completed)
    }

    func skipOnboarding() {
        store.setOnboardingState(.skipped)
    }

    func setReminder(
        windowClass: NotificationWindowClass,
        minutes: Int,
        enabled: Bool
    ) async {
        let before = store.notificationPreferences
        store.setReminder(windowClass: windowClass, minutes: minutes, enabled: enabled)
        guard store.notificationPreferences != before else { return }
        await notificationService.preferencesDidChange()
    }

    private func refreshLaunchAtLoginStatus() {
        launchAtLoginController.refreshStatus()
        launchAtLoginStatus = launchAtLoginController.status
    }
}
