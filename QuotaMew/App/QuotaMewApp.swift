import SwiftUI

@main
struct QuotaMewApp: App {
    @Environment(\.openSettings) private var openSettings
    @NSApplicationDelegateAdaptor(QuotaMewApplicationDelegate.self)
    private var applicationDelegate
    @State private var runtime: AppDependencies.Runtime

    init() {
        // The XCTest host must not migrate real preferences or reconcile system notifications.
        let runtime: AppDependencies.Runtime
        if AppRuntimeEnvironment.isRunningTests {
            let name = "QuotaMewHost-\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: name)!
            runtime = AppDependencies.makeRuntime(settingsStore: SettingsStore(defaults: defaults))
            defaults.removePersistentDomain(forName: name)
        } else {
            runtime = AppDependencies.makeRuntime()
        }
        _runtime = State(initialValue: runtime)
        applicationDelegate.configure(
            appModel: runtime.appModel,
            settingsModel: runtime.settingsModel,
            activityModel: runtime.activityModel
        )
    }

    var body: some Scene {
        let _ = configureSettingsRoute()
        Settings {
            SettingsView(
                model: runtime.settingsModel,
                appModel: runtime.appModel,
                activityModel: runtime.activityModel,
                showOnboarding: { applicationDelegate.showOnboardingAgain() }
            )
        }
    }

    private func configureSettingsRoute() {
        let action = openSettings
        applicationDelegate.settingsSceneRoute.open = { action() }
    }
}
