import Foundation

enum ResetCountdown {
    static func text(
        until resetAt: Date?,
        now: Date,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard let resetAt, resetAt.timeIntervalSince1970.isFinite,
              now.timeIntervalSince1970.isFinite else {
            return AppLocalization.string("Reset time unavailable", locale: locale)
        }

        let seconds = resetAt.timeIntervalSince(now)
        guard seconds > 0 else {
            return AppLocalization.string("Refresh needed", locale: locale)
        }

        guard let totalMinutes = Int(exactly: (seconds / 60).rounded(.up)),
              totalMinutes <= Int.max / 60 else {
            return AppLocalization.string("Reset time unavailable", locale: locale)
        }
        return AppLocalization.countdownDuration(totalMinutes: totalMinutes, locale: locale)
            ?? AppLocalization.string("Reset time unavailable", locale: locale)
    }
}
