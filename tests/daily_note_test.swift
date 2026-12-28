import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum DailyNoteTests {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let kaia = UUID(), emma = UUID()
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 8))!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 23, minute: 59))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29))!

        func drawing(_ child: UUID?, _ date: Date, _ note: String?) -> DailyNote.Drawing {
            .init(childID: child, createdAt: date, note: note)
        }
        func note(_ child: UUID?, _ day: Date, _ drawings: [DailyNote.Drawing]) -> String {
            DailyNote.Entry(childID: child, date: day, calendar: calendar).note(in: drawings)
        }

        let day = [
            drawing(kaia, morning, "Kaia's note"),
            drawing(emma, evening, "Emma's note"),
            drawing(kaia, nextDay, "Kaia tomorrow"),
        ]
        expect(note(kaia, evening, day) == "Kaia's note", "a child sees their own note at any time that day")
        expect(note(emma, morning, day) == "Emma's note", "the second child must not see the first child's note")
        expect(note(kaia, nextDay, day) == "Kaia tomorrow", "each day keeps its own note")
        expect(note(emma, nextDay, day) == "", "a child with no drawings that day has no note")

        expect(note(emma, morning, [day[0], drawing(emma, evening, nil)]) == "",
            "an empty note must not borrow another child's")
        expect(note(kaia, morning, [drawing(kaia, evening, "second"), drawing(kaia, morning, "first")]) == "first",
            "the earliest drawing's note wins, whatever the order")
        expect(note(kaia, morning, [drawing(kaia, morning, "  \n"), drawing(kaia, evening, "kept")]) == "kept",
            "a blank note must not hide a written one")
        expect(note(nil, morning, [day[0], drawing(nil, evening, "no child")]) == "no child",
            "drawings without a child keep a note of their own")

        let entry = DailyNote.Entry(childID: kaia, date: morning, calendar: calendar)
        expect(entry == .init(childID: kaia, date: evening, calendar: calendar), "one entry covers the whole day")
        expect(entry.sessionID == DailyNote.Entry(childID: kaia, date: evening, calendar: calendar).sessionID,
            "the editor stays the same all day")
        expect(entry.sessionID != DailyNote.Entry(childID: emma, date: morning, calendar: calendar).sessionID,
            "two children on one day need separate editors")
        expect(entry.sessionID != DailyNote.Entry(childID: kaia, date: nextDay, calendar: calendar).sessionID,
            "two days need separate editors")

        expect(DailyNote.stored("  hello\n") == "hello", "notes are saved without surrounding space")
        expect(DailyNote.stored(" \n ") == nil, "a blank note is saved as no note")

        print("daily note tests passed")
    }
}
