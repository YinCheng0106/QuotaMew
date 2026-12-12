import Foundation
@testable import QuotaMew

/// Offline contract probe only. No auth, network, ProviderID or app target membership.
/// Console Go v1 and the experimental local API have incompatible envelopes.
struct OpenCodeGoUsage: Equatable, Sendable {
    enum Failure: Error { case invalid, tooLarge, unavailable }
    enum Window: String, CaseIterable, Sendable { case rolling, weekly, monthly }
    struct Meter: Equatable, Sendable {
        let window: Window
        let usedPercent: Int
        let limited: Bool
        let resetAt: Date
    }
    private struct Envelope: Decodable {
        let usage: [String: WireMeter]
    }
    private struct WireMeter: Decodable {
        enum Status: String, Decodable { case ok, limited = "rate-limited" }
        let status: Status
        let percent: Int
        let resetsAt: String
    }
    let meters: [Meter]
    let observedAt: Date

    init(status: Int, bytes: Data, observedAt: Date) throws {
        guard status == 200 else { throw Failure.unavailable }
        guard bytes.count <= 16_384 else { throw Failure.tooLarge }
        guard let response = try? JSONDecoder().decode(Envelope.self, from: bytes),
              response.usage.count == Window.allCases.count else { throw Failure.invalid }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.observedAt = observedAt
        meters = try Window.allCases.map { window in
            guard let item = response.usage[window.rawValue], (0...100).contains(item.percent),
                  item.resetsAt.utf8.count <= 32,
                  let reset = formatter.date(from: item.resetsAt), reset > observedAt,
                  formatter.string(from: reset) == item.resetsAt else { throw Failure.invalid }
            return Meter(window: window, usedPercent: item.percent, limited: item.status == .limited, resetAt: reset)
        }
    }

    // Only the weekly UTC calendar boundary is independently specified.
    func weeklyPacing() -> QuotaPacing {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let week = calendar.dateInterval(of: .weekOfYear, for: observedAt),
              let weekly = meters.first(where: { $0.window == .weekly }),
              weekly.resetAt == week.end else { return .insufficientData }
        return .project(cycle: .established(start: week.start, end: week.end, durationSeconds: 604_800),
                        observedAt: observedAt, usedPercent: Double(weekly.usedPercent))
    }
}
