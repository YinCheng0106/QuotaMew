import XCTest
@testable import QuotaMew

final class OpenCodeGoUsageTests: XCTestCase {
    private let observedAt = ISO8601DateFormatter().date(from: "2026-11-18T12:00:00Z")!
    private let payload = """
    {"workspace":"FAKE_PRIVATE","usage":{
      "rolling":{"status":"ok","percent":0,"resetsAt":"2026-11-18T17:00:00.000Z"},
      "weekly":{"status":"ok","percent":68,"resetsAt":"2026-11-23T00:00:00.000Z"},
      "monthly":{"status":"rate-limited","percent":100,"resetsAt":"2026-12-01T00:00:00.000Z"}}}
    """

    func testFixedWeeklyBoundaryAndUnknownFields() throws {
        let sample = try OpenCodeGoUsage(status: 200, bytes: Data(payload.utf8), observedAt: observedAt)
        XCTAssertEqual(sample.meters.map(\.usedPercent), [0, 68, 100])
        XCTAssertEqual(sample.meters.map(\.limited), [false, false, true])
        XCTAssertFalse(String(reflecting: sample).contains("FAKE_PRIVATE"))
        XCTAssertEqual(sample.weeklyPacing().differenceInPercentagePoints ?? -999,
                       68 - 250.0 / 7, accuracy: 0.001)
        let inconsistent = payload.replacingOccurrences(of: "11-23", with: "11-24")
        let other = try OpenCodeGoUsage(status: 200, bytes: Data(inconsistent.utf8), observedAt: observedAt)
        XCTAssertEqual(other.weeklyPacing(), .insufficientData)
    }

    func testMissingInvalidStaleOrExperimentalInputFailsClosed() {
        for (from, to) in [("monthly", "unknown"), ("68", "68.5"), ("68", "true"), ("68", "101"),
                           ("11-23", "11-16"), ("ok", "future"), ("usage", "data"),
                           ("2026-11-23T00:00:00.000Z", "1795392000000")] {
            let bytes = Data(payload.replacingOccurrences(of: from, with: to).utf8)
            XCTAssertThrowsError(try OpenCodeGoUsage(status: 200, bytes: bytes, observedAt: observedAt))
        }
        XCTAssertThrowsError(try OpenCodeGoUsage(status: 200, bytes: Data(count: 16_385), observedAt: observedAt))
        for status in [401, 403, 503] {
            XCTAssertThrowsError(try OpenCodeGoUsage(status: status, bytes: Data(payload.utf8), observedAt: observedAt))
        }
    }
}
