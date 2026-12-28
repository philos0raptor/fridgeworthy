import Foundation

/// Whose data the app has open on this phone.
nonisolated enum LocalStoreOwner: Hashable {
    case account(UUID)
    /// Debug preview without an account.
    case preview
}

/// Decides which file holds each account's children and artwork, so one account never sees
/// another's.
nonisolated enum AccountStorePolicy {
    /// The single file every account shared before accounts were separated.
    static let sharedFileName = "default.store"

    /// The older shared file goes to the first account to sign in, and stays with it.
    static func sharedFileOwner(recorded: UUID?, opening owner: LocalStoreOwner, sharedFileExists: Bool) -> UUID? {
        if let recorded { return recorded }
        guard sharedFileExists, case .account(let id) = owner else { return nil }
        return id
    }

    static func fileName(for owner: LocalStoreOwner, sharedFileOwner: UUID?) -> String {
        switch owner {
        case .account(let id) where id == sharedFileOwner: sharedFileName
        case .account(let id): "account-\(id.uuidString.lowercased()).store"
        case .preview: "preview.store"
        }
    }
}
