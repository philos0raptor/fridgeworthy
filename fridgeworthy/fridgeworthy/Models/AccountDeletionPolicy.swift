import Foundation

/// Decides what to tell a parent about deleting their account. It never says "deleted", or
/// "nothing was deleted", unless that is certain.
nonisolated enum AccountDeletionPolicy {
    enum Failure: Error {
        /// The request never left the phone.
        case notSent
        /// The server turned the sign-in down, so it can't say what happened to the account.
        case signInExpired
        /// The request went out, but no clear "deleted" came back.
        case noAnswer
    }

    enum Problem: Equatable {
        case nothingDeleted, notConfirmed, signInExpired
    }

    /// `askedBefore` is true when an earlier request may have reached the server.
    static func problem(for failure: Failure, askedBefore: Bool) -> Problem {
        switch failure {
        case .notSent: askedBefore ? .notConfirmed : .nothingDeleted
        case .signInExpired: .signInExpired
        case .noAnswer: .notConfirmed
        }
    }

    /// Only errors from before a connection opens. A dropped connection or a timeout may come
    /// after the server has started deleting.
    static func neverSent(_ code: URLError.Code) -> Bool {
        switch code {
        case .notConnectedToInternet, .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost,
             .dataNotAllowed, .internationalRoamingOff: true
        default: false
        }
    }

    /// Whether the login service said no, rather than being busy or broken.
    static func isRefusal(statusCode: Int) -> Bool {
        (400..<500).contains(statusCode) && statusCode != 408 && statusCode != 429
    }
}

/// What the account holds. A nil count means the app couldn't check, so it gives no number.
nonisolated struct AccountContents: Equatable {
    struct Drawing {
        let id: UUID
        let isUploaded: Bool
        let hasUnsentPhoto: Bool
    }

    enum Kind { case children, drawings, wallpapers, signIn }

    struct Line: Equatable {
        let kind: Kind
        let text: String
    }

    var children: Int?
    var drawings: Int?
    var wallpapers: Int?
    var phoneOnly: Int

    /// What the phone alone can tell. Drawings may exist that this phone hasn't seen.
    init(localChildren: Int, localDrawings: [Drawing], hasCheckedCloud: Bool) {
        children = hasCheckedCloud ? localChildren : nil
        drawings = hasCheckedCloud ? localDrawings.count : nil
        wallpapers = nil
        phoneOnly = localDrawings.count { !$0.isUploaded || $0.hasUnsentPhoto }
    }

    /// Everything on the phone and in the cloud, each counted once.
    init(localChildren: Set<UUID>, localDrawings: [Drawing], cloudChildren: Set<UUID>, cloudDrawings: Set<UUID>, wallpapers: Int) {
        children = localChildren.union(cloudChildren).count
        drawings = Set(localDrawings.map(\.id)).union(cloudDrawings).count
        self.wallpapers = wallpapers
        // The cloud may have a drawing whose upload was never confirmed to the phone.
        phoneOnly = localDrawings.count { $0.hasUnsentPhoto || (!$0.isUploaded && !cloudDrawings.contains($0.id)) }
    }

    var lines: [Line] {
        [
            Self.line(.children, children, one: "1 child", many: "children", unknown: "Your children"),
            Self.line(.drawings, drawings, one: "1 drawing, with its note", many: "drawings, with their notes",
                      unknown: "Your drawings, with their notes"),
            Self.line(.wallpapers, wallpapers, one: "1 wallpaper", many: "wallpapers", unknown: "Your wallpapers"),
            Line(kind: .signIn, text: "Your sign-in"),
        ].compactMap { $0 }
    }

    var phoneOnlyWarning: String? {
        switch phoneOnly {
        case 0: nil
        case 1: "1 drawing is saved only on this phone. It will be deleted too."
        default: "\(phoneOnly) drawings are saved only on this phone. They will be deleted too."
        }
    }

    var phoneOnlyRemovalWarning: String? {
        switch phoneOnly {
        case 0: nil
        case 1: "1 drawing is saved only on this phone. Removing this copy deletes it for good."
        default: "\(phoneOnly) drawings are saved only on this phone. Removing this copy deletes them for good."
        }
    }

    private static func line(_ kind: Kind, _ count: Int?, one: String, many: String, unknown: String) -> Line? {
        switch count {
        case nil: Line(kind: kind, text: unknown)
        case 0: nil
        case 1: Line(kind: kind, text: one)
        case let count?: Line(kind: kind, text: "\(count) \(many)")
        }
    }
}
