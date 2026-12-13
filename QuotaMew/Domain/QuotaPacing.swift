import Foundation

/// Describes one observation. No forecast, preferred spending rate or token conversion.
enum QuotaPacing: Equatable, Sendable {
    enum Cycle: Equatable, Sendable {
        case established(start: Date, end: Date, durationSeconds: Int)
        case rolling
        case unknown
    }

    case insufficientData
    case observed(elapsedPercent: Double, usedPercent: Double)

    var differenceInPercentagePoints: Double? {
        guard case let .observed(elapsed, used) = self else { return nil }
        return used - elapsed
    }

    static func project(cycle: Cycle, observedAt: Date, usedPercent: Double?) -> Self {
        guard case let .established(start, end, seconds) = cycle,
              seconds > 0, end.timeIntervalSince(start) == Double(seconds),
              observedAt >= start, observedAt < end,
              let usedPercent, (0...100).contains(usedPercent) else { return .insufficientData }
        let elapsed = observedAt.timeIntervalSince(start) / Double(seconds)
        guard (0..<1).contains(elapsed) else { return .insufficientData }
        return .observed(elapsedPercent: elapsed * 100, usedPercent: usedPercent)
    }
}
