import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum AccountStorePolicyTests {
    static func main() {
        let first = UUID(), second = UUID()
        func open(_ owner: LocalStoreOwner, recorded: UUID?, exists: Bool) -> (file: String, owner: UUID?) {
            let shared = AccountStorePolicy.sharedFileOwner(recorded: recorded, opening: owner, sharedFileExists: exists)
            return (AccountStorePolicy.fileName(for: owner, sharedFileOwner: shared), shared)
        }

        // New install.
        let a = open(.account(first), recorded: nil, exists: false)
        let b = open(.account(second), recorded: nil, exists: false)
        expect(a.file != b.file, "two accounts never share a file")
        expect(a.owner == nil, "nothing to claim on a new install")
        expect(a.file != AccountStorePolicy.sharedFileName, "a new install does not create the shared file")

        // Update from a version where every account shared one file.
        let preview = open(.preview, recorded: nil, exists: true)
        expect(preview.owner == nil && preview.file != AccountStorePolicy.sharedFileName,
            "preview mode never claims a family's data")
        let claimed = open(.account(first), recorded: nil, exists: true)
        expect(claimed.file == AccountStorePolicy.sharedFileName && claimed.owner == first,
            "the first account keeps the existing data")
        let next = open(.account(second), recorded: claimed.owner, exists: true)
        expect(next.file != AccountStorePolicy.sharedFileName && next.owner == first,
            "a second account cannot open or claim it")
        expect(open(.account(first), recorded: first, exists: true).file == AccountStorePolicy.sharedFileName,
            "the first account gets its data back on the next sign-in")
        print("account store policy tests passed")
    }
}
