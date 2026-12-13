import XCTest
@testable import QuotaMew

final class QuotaPacingTests: XCTestCase {
    func testDescriptiveProgressAndHalfOpenBoundary() {
        let start = Date(timeIntervalSince1970: 2_000_000_000)
        let cycle = QuotaPacing.Cycle.established(start: start, end: start.addingTimeInterval(10_000),
                                                 durationSeconds: 10_000)
        for percent in 0..<100 {
            let value = QuotaPacing.project(cycle: cycle, observedAt: start.addingTimeInterval(Double(percent * 100)),
                                            usedPercent: 68)
            XCTAssertEqual(value.differenceInPercentagePoints ?? -999, 68 - Double(percent), accuracy: 0.00001)
        }
        for seconds in [-1, 10_000, 10_001] {
            XCTAssertEqual(QuotaPacing.project(cycle: cycle, observedAt: start.addingTimeInterval(Double(seconds)),
                                               usedPercent: 0), .insufficientData)
        }
    }

    func testMissingEvidenceAndInvalidRangesNeverCreateProgress() {
        let date = Date(timeIntervalSince1970: 2_000_000_000)
        let end = date.addingTimeInterval(100)
        for cycle in [QuotaPacing.Cycle.unknown, .rolling, .established(start: date, end: end, durationSeconds: 99),
                      .established(start: date, end: date, durationSeconds: 0)] {
            XCTAssertNil(QuotaPacing.project(cycle: cycle, observedAt: date, usedPercent: 20).differenceInPercentagePoints)
        }
        for percent: Double? in [nil, -.infinity, .nan, -0.1, 100.1] {
            XCTAssertEqual(QuotaPacing.project(cycle: .established(start: date, end: end, durationSeconds: 100),
                                               observedAt: date, usedPercent: percent), .insufficientData)
        }
    }
}
