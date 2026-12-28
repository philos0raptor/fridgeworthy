import Foundation

/// A finished wallpaper saved in the cloud.
nonisolated struct PastWallpaper: Identifiable, Hashable, Sendable {
    let id: UUID
    let styleName: String
    let createdAt: Date
    let periodStart: Date?
    let periodEnd: Date?

    /// The week or month of art it was made from. Older and outdated wallpapers don't have one.
    func collection(calendar: Calendar = .current) -> String? {
        guard let periodStart, let periodEnd, periodStart < periodEnd else { return nil }
        // The end is the first moment after the period.
        let lastDay = periodEnd.addingTimeInterval(-1)
        let days = calendar.dateComponents([.day], from: periodStart, to: periodEnd).day ?? 0
        var month = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).month(.wide).year()
        var day = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).day()
        month.locale = calendar.locale ?? .current
        day.locale = calendar.locale ?? .current
        if days > 10 { return periodStart.formatted(month) }
        return "\(periodStart.formatted(day)) – \(lastDay.formatted(day))"
    }
}
