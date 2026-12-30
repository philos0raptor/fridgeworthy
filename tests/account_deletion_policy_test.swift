import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum AccountDeletionPolicyTests {
    static func main() {
        typealias Policy = AccountDeletionPolicy

        expect(Policy.problem(for: .notSent, askedBefore: false) == .nothingDeleted,
            "nothing was deleted if no request ever left the phone")
        expect(Policy.problem(for: .notSent, askedBefore: true) == .notConfirmed,
            "an earlier request may have deleted something")
        expect(Policy.problem(for: .noAnswer, askedBefore: false) == .notConfirmed,
            "a lost reply is not proof either way")
        expect(Policy.problem(for: .signInExpired, askedBefore: true) == .signInExpired,
            "an expired sign-in offers to remove the phone's copy")

        expect(Policy.neverSent(.notConnectedToInternet), "offline means nothing was sent")
        expect(!Policy.neverSent(.timedOut) && !Policy.neverSent(.networkConnectionLost),
            "a timeout or dropped connection may come after the server started")
        expect(Policy.isRefusal(statusCode: 400) && Policy.isRefusal(statusCode: 403), "4xx is a refusal")
        expect(!Policy.isRefusal(statusCode: 429) && !Policy.isRefusal(statusCode: 503),
            "a busy or broken login service has not refused")

        let a = UUID(), b = UUID(), c = UUID()
        let drawings = [
            AccountContents.Drawing(id: a, isUploaded: true, hasUnsentPhoto: false),
            AccountContents.Drawing(id: b, isUploaded: false, hasUnsentPhoto: false),
            AccountContents.Drawing(id: c, isUploaded: true, hasUnsentPhoto: true),
        ]
        let unchecked = AccountContents(localChildren: 1, localDrawings: drawings, hasCheckedCloud: false)
        expect(unchecked.lines.map(\.text) == ["Your children", "Your drawings, with their notes", "Your wallpapers", "Your sign-in"],
            "no numbers the app isn't sure of")
        expect(unchecked.phoneOnly == 2, "counts drawings and replaced photos not uploaded yet")

        let child = UUID()
        let full = AccountContents(localChildren: [child], localDrawings: drawings,
            cloudChildren: [child, UUID()], cloudDrawings: [a, b, c, UUID()], wallpapers: 1)
        expect(full.lines.map(\.text) == ["2 children", "4 drawings, with their notes", "1 wallpaper", "Your sign-in"],
            "each child and drawing is counted once")
        expect(full.phoneOnlyWarning == "1 drawing is saved only on this phone. It will be deleted too.",
            "a drawing the cloud has isn't called phone-only")

        let empty = AccountContents(localChildren: [], localDrawings: [], cloudChildren: [], cloudDrawings: [], wallpapers: 0)
        expect(empty.lines.map(\.text) == ["Your sign-in"] && empty.phoneOnlyWarning == nil, "empty rows are left out")
        print("account deletion policy tests passed")
    }
}
