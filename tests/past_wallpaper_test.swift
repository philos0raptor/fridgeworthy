import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum PastWallpaperTests {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US")
        func date(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
        }
        func label(_ start: Date?, _ end: Date?) -> String? {
            PastWallpaper(id: UUID(), styleName: "Watercolor", createdAt: Date(), periodStart: start, periodEnd: end)
                .collection(calendar: calendar)
        }

        expect(label(date(12, 20), date(12, 27)) == "Dec 20 – Dec 26", "a week ends on its last day, not the next one")
        expect(label(date(2, 1), date(3, 1)) == "February 2026", "the shortest month is still a month")
        expect(label(date(10, 25), date(11, 1)) == "Oct 25 – Oct 31", "a week label survives month ends")
        expect(label(date(11, 1), date(11, 8)) == "Nov 1 – Nov 7", "a week with a clock change is still a week")
        expect(label(nil, date(12, 27)) == nil, "an outdated wallpaper has no collection")
        print("past wallpaper tests passed")
    }
}
