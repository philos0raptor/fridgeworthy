import Foundation

/// Remembers deletions that didn't finish, so closing the app never leaves a parent wondering
/// or a family's photos behind.
enum AccountDeletionRecord {
    /// Accounts a deletion request may have reached the server for, and whether the parent has
    /// since closed the "we couldn't confirm" screen.
    private static let requestedKey = "accountDeletionsRequested"
    /// Accounts whose copy on this phone still has to be removed.
    private static let toEraseKey = "accountCopiesToErase"
    private static var defaults: UserDefaults { .standard }

    private static var requested: [String: Bool] {
        get { defaults.dictionary(forKey: requestedKey) as? [String: Bool] ?? [:] }
        set { defaults.set(newValue, forKey: requestedKey) }
    }

    static var requestedAccounts: [UUID] { requested.keys.sorted().compactMap(UUID.init) }

    static func wasRequested(_ id: UUID) -> Bool { requested[id.uuidString] != nil }
    static func wasClosed(_ id: UUID) -> Bool { requested[id.uuidString] == true }
    static func markRequested(_ id: UUID) { requested[id.uuidString] = false }
    static func markClosed(_ id: UUID) {
        if wasRequested(id) { requested[id.uuidString] = true }
    }
    static func forgetRequest(_ id: UUID) { requested[id.uuidString] = nil }

    private(set) static var accountsToErase: Set<UUID> {
        get { Set((defaults.stringArray(forKey: toEraseKey) ?? []).compactMap(UUID.init)) }
        set { defaults.set(newValue.map(\.uuidString), forKey: toEraseKey) }
    }

    static func markToErase(_ id: UUID) {
        accountsToErase.insert(id)
        forgetRequest(id)
    }

    static func markErased(_ id: UUID) { accountsToErase.remove(id) }

    /// Signing in again proves the account still exists, so its copy must stay.
    static func signedIn(_ id: UUID) {
        forgetRequest(id)
        markErased(id)
    }
}
