import AppKit
import SwiftUI
import XCTest
@testable import QuotaMew

@MainActor
final class ProviderCapabilityInterfaceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let english = Locale(identifier: "en")

    func testFeatureVisibilityComesFromContractAndNeverFromEnablementOrSource() {
        let codex = ProviderInterfacePresentation(providerID: .codex)
        let claude = ProviderInterfacePresentation(providerID: .claude)
        XCTAssertTrue(codex.showsAccountActivity && codex.showsInsights && codex.showsReserve && codex.showsResetNotifications)
        XCTAssertFalse(claude.showsAccountActivity || claude.showsInsights || claude.showsReserve || claude.showsResetNotifications)
        XCTAssertTrue(claude.capabilities.offers(.quota))
        XCTAssertTrue(claude.capabilities.offers(.resetTimeDisplay))
        for enabled in [false, true] {
            for runtime in [ProviderRuntimeAvailability.available, .unavailable(.awaitingSource)] {
                let assessment = claude.capabilities.assessment(for: .quota, runtime: runtime,
                    enablement: .init(providerEnabled: enabled, featureEnabled: true))
                XCTAssertEqual(assessment.support, .conditional)
                XCTAssertEqual(assessment.isUsable, enabled && runtime == .available)
                XCTAssertFalse(claude.capabilities.assessment(for: .resetNotifications, runtime: runtime,
                    enablement: .init(providerEnabled: enabled, featureEnabled: true)).isUsable)
            }
        }
    }

    func testRuntimeProductCategoriesAndVerificationAreIndependent() {
        let expected: [(ClaudeInterfaceFixture, String)] = [
            (.awaiting, "Awaiting quota source"), (.fiveHour, "Usage available"),
            (.sevenDay, "Usage available"), (.both, "Usage available"),
            (.resetOnly, "Only reset time is available"),
            (.stale, "Quota data is out of date"), (.invalid, "Quota source could not be read"),
            (.unsupported, "Quota source needs an update"), (.unavailable, "Quota source unavailable"),
            (.disabled, "Provider disabled")]
        for (fixture, title) in expected {
            let state = fixture.state(at: now)
            let presentation = ProviderStatePresentation(state: state, now: now, locale: english)
            XCTAssertEqual(presentation.title, title)
            XCTAssertEqual(presentation.supportLabel, "Experimental / Unverified")
            if fixture == .awaiting {
                XCTAssertEqual(presentation.kind, .unavailable)
                XCTAssertFalse(presentation.title.contains("sign-in"))
                XCTAssertFalse(presentation.title.contains("failed"))
            }
            if ![.fiveHour, .sevenDay, .both, .resetOnly].contains(fixture) {
                XCTAssertTrue(ProviderWindowsPresentation(state: state, now: now).regularWindows.isEmpty)
            }
        }
    }

    func testClockRollbackAndNonCurrentStatesCannotPublishClaudeQuota() {
        let fresh = ClaudeInterfaceFixture.both.state(at: now)
        XCTAssertNotNil(fresh.currentPublication(at: now.addingTimeInterval(-300)).snapshot)
        XCTAssertNil(fresh.currentPublication(at: now.addingTimeInterval(-301)).snapshot)
        for status in [ProviderStatus.stale, .loading, .disabled, .failed(.refreshFailed)] {
            let state = ProviderState(providerID: .claude, status: status, snapshot: fresh.snapshot)
            XCTAssertNil(state.currentPublication(at: now).snapshot)
        }
    }

    func testAccessibilityCopyIsCompleteLocalizedAndSafeInEveryState() {
        for language in ["en", "zh-Hant-TW"] {
            let locale = Locale(identifier: language)
            for fixture in ClaudeInterfaceFixture.allCases {
                let p = ProviderStatePresentation(state: fixture.state(at: now), now: now, locale: locale)
                XCTAssertTrue(p.accessibilityDescription.contains(p.title))
                XCTAssertTrue(p.accessibilityDescription.contains(p.supportLabel!))
                if let detail = p.detail { XCTAssertTrue(p.accessibilityDescription.contains(detail)) }
                for unsafe in ["awaitingSource", "sourceUnavailable", "schemaVersion", "ENOENT", "EACCES", "generation", "/Users/", "M2B"] {
                    XCTAssertFalse(p.accessibilityDescription.contains(unsafe))
                }
                if language != "en" {
                    XCTAssertTrue(p.title.contains("額度") || p.title.contains("使用量") || p.title.contains("提供者"))
                }
            }
        }
    }

    func testPinnedClaudeHasNoFabricatedQuotaOrFallbackAndValidPartialWindowsRender() {
        for fixture in ClaudeInterfaceFixture.allCases {
            let state = fixture.state(at: now)
            for selection in [MenuBarQuotaSelection.fiveHour, .weekly, .lunaReserve] {
                let bar = MenuBarPresentation(providerStates: [state], persistedPinnedProviderRawValue: "claude",
                    displayStyle: .single, quotaSelection: selection, mode: .remaining, now: now)
                XCTAssertEqual(bar.selectedProvider, .claude)
                let hasWindow = (selection == .fiveHour && [.fiveHour, .both].contains(fixture))
                    || (selection == .weekly && [.sevenDay, .both].contains(fixture))
                XCTAssertEqual(bar.availability == .renderable, hasWindow)
                XCTAssertEqual(bar.metrics.first?.usage != nil, hasWindow)
                if !hasWindow { XCTAssertTrue(bar.compactText(locale: english)?.contains("—") == true) }
            }
        }
        let fresh = ClaudeInterfaceFixture.both.state(at: now)
        XCTAssertEqual(ProviderStatePresentation(state: fresh, now: now.addingTimeInterval(900), locale: english).kind,
                       .available, "M3 keeps the exact 15-minute boundary current")
        let expired = fresh.currentPublication(at: now.addingTimeInterval(901))
        XCTAssertNil(expired.snapshot)
        XCTAssertEqual(ProviderStatePresentation(state: expired, now: now.addingTimeInterval(901), locale: english).title,
                       "Quota data is out of date")
    }

    func testActivityEntryPointsRejectUnsupportedProviderBeforeCreatingWindow() async {
        let service = ActivityService(sources: [], store: ActivitySnapshotStore(), consent: { _ in true })
        let model = ActivityModel(service: service, providerID: .claude, initiallyEnabled: true)
        let controller = ActivityWindowController(model: model, openSettings: {}, activate: {})
        controller.show()
        XCTAssertNil(controller.window)
        controller.teardown()
        let menu = StatusItemContextMenu(refresh: {}, openSettings: {}, quit: {}, activityProviderID: .claude, locale: english)
        XCTAssertFalse(menu.menu.items.contains { $0.title.contains("Activity") })
        let codexMenu = StatusItemContextMenu(refresh: {}, openSettings: {}, quit: {}, locale: english)
        XCTAssertTrue(codexMenu.menu.items.contains { $0.title == "Account Activity…" })
        menu.teardown(); codexMenu.teardown()
        await service.shutdown()
    }

    func testInsightsRequireBothCapabilities() throws {
        let projection = try XCTUnwrap(ActivityProjection.query(activitySnapshot()))
        XCTAssertNotNil(ActivityPresentation(projection: projection, period: .sevenDays, locale: english).insights)
        XCTAssertNil(ActivityPresentation(projection: projection, period: .sevenDays, locale: english, providerID: .claude).insights)
    }

    func testSettingsEnablementDoesNotChangeSupportOrReserveAndCannotEnableClaudeActivity() {
        let name = "CapabilityInterface-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SettingsStore(defaults: defaults)
        let app = AppDependencies.makePreviewModel()
        let model = SettingsModel(store: store, appModel: app, notificationService: CapabilityNotificationService())
        for enabled in [false, true] {
            store.setProvider(.claude, enabled: enabled)
            XCTAssertEqual(store.isClaudeEnabled, enabled)
            XCTAssertFalse(store.isActivityEnabled(.claude))
            model.setPinnedProvider(.claude)
            XCTAssertFalse(model.offersPinnedProviderReserve)
            XCTAssertEqual(ProviderInterfacePresentation(providerID: .claude).supportLabel(locale: english), "Experimental / Unverified")
        }
        model.setPinnedProvider(.codex)
        XCTAssertTrue(model.offersPinnedProviderReserve)
    }

    func testNewProductCopyHasEnglishAndTaiwanTraditionalChineseParity() {
        let copy: [(String.LocalizationValue, String, String)] = [
            ("Quota display requires a compatible, up-to-date local source. Enabling the provider does not set up that source.", "Quota display requires a compatible, up-to-date local source. Enabling the provider does not set up that source.", "額度顯示需要相容且最新的本機來源。啟用提供者不會自動設定來源。"),
            ("Quota display is supported.", "Quota display is supported.", "支援額度顯示。"),
            ("Account Activity, Activity Insights, Reserve, and reset notifications are not supported yet.", "Account Activity, Activity Insights, Reserve, and reset notifications are not supported yet.", "目前尚不支援帳號活動、活動洞察、Reserve 與額度重設通知。"),
            ("Awaiting source", "Awaiting source", "等待來源"),
            ("Awaiting quota source", "Awaiting quota source", "等待額度來源"),
            ("No quota has been received from a compatible local source yet. Source setup is not available in QuotaMew yet.", "No quota has been received from a compatible local source yet. Source setup is not available in QuotaMew yet.", "尚未收到相容本機來源提供的額度。QuotaMew 目前尚未提供來源設定功能。"),
            ("Quota data is out of date", "Quota data is out of date", "額度資料已過期"),
            ("Previous values are hidden until up-to-date quota arrives.", "Previous values are hidden until up-to-date quota arrives.", "收到最新額度前，會隱藏先前的數值。"),
            ("Source unsupported", "Source unsupported", "來源不相容"),
            ("Quota source needs an update", "Quota source needs an update", "額度來源需要更新"),
            ("This source version or format is not supported. Current quota cannot be displayed.", "This source version or format is not supported. Current quota cannot be displayed.", "尚不支援這個來源的版本或格式，因此無法顯示目前額度。"),
            ("Source unreadable", "Source unreadable", "無法讀取來源"),
            ("Quota source could not be read", "Quota source could not be read", "無法讀取額度來源"),
            ("The source did not contain valid quota information. Waiting for a valid update.", "The source did not contain valid quota information. Waiting for a valid update.", "來源未提供有效的額度資訊，正在等待有效資料。"),
            ("Sign-in needed", "Sign-in needed", "需要登入"),
            ("Quota source needs sign-in", "Quota source needs sign-in", "額度來源需要登入"),
            ("The source reports that sign-in is needed to provide quota.", "The source reports that sign-in is needed to provide quota.", "來源回報需要登入才能提供額度。"),
            ("Source unavailable", "Source unavailable", "來源無法使用"),
            ("Quota source unavailable", "Quota source unavailable", "額度來源無法使用"),
            ("Current quota cannot be read from the local source. No previous values are shown.", "Current quota cannot be read from the local source. No previous values are shown.", "目前無法從本機來源讀取額度，因此不顯示先前的數值。"),
            ("Reset notifications apply to: %@", "Reset notifications apply to: %@", "額度重設通知適用於：%@"),
            ("Overview shows the available 5-hour and Weekly quota together.", "Overview shows the available 5-hour and Weekly quota together.", "總覽會同時顯示可用的 5 小時與每週額度。"),
            ("The selected quota is not supported by this provider. Choose 5-hour or Weekly.", "The selected quota is not supported by this provider. Choose 5-hour or Weekly.", "這個提供者不支援目前選取的額度，請選擇 5 小時或每週額度。"),
        ]
        for (key, en, zh) in copy {
            XCTAssertEqual(AppLocalization.string(key, locale: english), en)
            XCTAssertEqual(AppLocalization.string(key, locale: Locale(identifier: "zh-Hant-TW")), zh)
        }
    }

    func testNativeSyntheticMatrixAndOptionalRenderEvidence() throws {
        let renderDate = Date.now
        let output = ProcessInfo.processInfo.environment["QUOTAMEW_M4_RENDER_DIR"]
        if let output { try FileManager.default.createDirectory(atPath: output, withIntermediateDirectories: true) }
        let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        for language in ["en", "zh-Hant-TW"] {
            for dark in [false, true] {
                for width in [348.0, 420.0, 560.0, 760.0] {
                    // A static native host only: no runtime assembly, provider I/O, or real settings.
                    for fixture in ClaudeInterfaceFixture.allCases {
                        let state = fixture.state(at: renderDate)
                        let root = VStack(alignment: .leading, spacing: 8) {
                            ProviderCardView(state: state, usagePresentationMode: .remaining, now: renderDate)
                            Toggle("Claude Code (Experimental, Unverified)", isOn: .constant(fixture != .disabled))
                            ProviderCapabilityDetailsView(state: state, isEnabled: fixture != .disabled, now: renderDate)
                        }
                        .padding(16).frame(width: width)
                        .environment(\.locale, Locale(identifier: language))
                        .environment(\.colorScheme, dark ? .dark : .light)
                        .background(dark ? Color.black : Color.white)
                        let host = NSHostingView(rootView: root)
                        let size = host.fittingSize
                        window.setContentSize(size)
                        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                        window.contentView = host
                        host.setFrameSize(size)
                        host.layoutSubtreeIfNeeded()
                        window.displayIfNeeded()
                        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: rep)
                        XCTAssertEqual(host.bounds.width, width, accuracy: 1)
                        XCTAssertGreaterThan(host.bounds.height, 150)
                        XCTAssertLessThan(host.bounds.height, 600)
                        if let output {
                            let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                            try png.write(to: URL(fileURLWithPath: output).appendingPathComponent("\(language)-\(dark ? "dark" : "light")-\(Int(width))-\(fixture.rawValue).png"))
                        }
                        window.contentView = nil
                    }
                }
            }
        }
    }
}

@MainActor
private final class CapabilityNotificationService: NotificationServicing {
    func evaluate(_ providerStates: [ProviderState], now: Date) async {}
    #if DEBUG
    func sendTestNotification() async throws {}
    #endif
}
