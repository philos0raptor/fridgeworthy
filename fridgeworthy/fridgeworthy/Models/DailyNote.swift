import Foundation

/// The rules for a child's note about one day. It is kept on every drawing the child has that day.
nonisolated enum DailyNote {
    struct Drawing {
        let childID: UUID?
        let createdAt: Date
        let note: String?
    }

    /// Whose note it is, and for which day.
    struct Entry: Equatable {
        let childID: UUID?
        let day: Date
        private let calendar: Calendar

        init(childID: UUID?, date: Date, calendar: Calendar) {
            self.childID = childID
            self.day = calendar.startOfDay(for: date)
            self.calendar = calendar
        }

        /// Names the open editor, so messages from another child's or day's editor are ignored.
        var sessionID: String {
            "\(day.timeIntervalSince1970)-\(childID?.uuidString ?? "none")"
        }

        func contains(childID: UUID?, createdAt: Date) -> Bool {
            childID == self.childID && calendar.isDate(createdAt, inSameDayAs: day)
        }

        /// The first written note, earliest drawing first, or an empty string.
        func note(in drawings: [Drawing]) -> String {
            drawings
                .filter { contains(childID: $0.childID, createdAt: $0.createdAt) }
                .sorted { $0.createdAt < $1.createdAt }
                .lazy
                .compactMap { DailyNote.stored($0.note ?? "") }
                .first ?? ""
        }
    }

    /// The text as it is saved: trimmed, with nil for no note.
    static func stored(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
