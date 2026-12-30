import Foundation
import SwiftData
import UserNotifications

/// Runs "Delete account" from the warning to the sign-in screen.
@MainActor
@Observable
final class AccountDeletionViewModel {
    enum Stage: Equatable {
        case warning, deleting, noConnection, notConfirmed, signInExpired, removing, done
    }

    /// Nil while the flow is closed.
    private(set) var stage: Stage?
    private(set) var contents: AccountContents?
    private(set) var hasPhoneCopy = true
    /// Goes up each time stopped uploads and downloads should start again.
    private(set) var resumeCount = 0
    /// Settings comes back when a flow that started there is closed.
    private(set) var returnsToSettings = false

    private var accountID: UUID?
    private var expiredAccountID: UUID?
    private var hasStoppedWork = false
    private let supabaseService = SupabaseService.shared

    // MARK: - Opening and closing

    func open(accountID: UUID, hasCheckedCloud: Bool) {
        returnsToSettings = true
        // Signing in again clears the record, and then the account can be deleted as usual.
        let isExpired = expiredAccountID == accountID && AccountDeletionRecord.wasRequested(accountID)
        show(isExpired ? .signInExpired : .warning, for: accountID, hasCheckedCloud: hasCheckedCloud)
    }

    /// Picks up a deletion that was never confirmed before the app closed.
    func resumeUnfinished(signedInAs current: UUID?) {
        guard stage == nil else { return }
        if let current {
            guard AccountDeletionRecord.wasRequested(current), !AccountDeletionRecord.wasClosed(current) else { return }
            show(.notConfirmed, for: current, hasCheckedCloud: false)
        } else if let id = AccountDeletionRecord.requestedAccounts.first(where: AccountStores.hasCopy) {
            show(.signInExpired, for: id, hasCheckedCloud: false)
        }
    }

    func close() {
        guard let accountID, stage != .deleting, stage != .removing else { return }
        AccountDeletionRecord.markClosed(accountID)
        finish()
        if hasStoppedWork {
            hasStoppedWork = false
            resumeCount += 1
        }
    }

    /// The sign-in screen has taken over.
    func finish() {
        stage = nil
        accountID = nil
        contents = nil
    }

    private func show(_ stage: Stage, for accountID: UUID, hasCheckedCloud: Bool) {
        self.accountID = accountID
        self.stage = stage
        let context = AccountStores.container(for: .account(accountID)).mainContext
        let children = (try? context.fetch(FetchDescriptor<Child>())) ?? []
        let drawings = ((try? context.fetch(FetchDescriptor<Artwork>())) ?? []).map {
            AccountContents.Drawing(id: $0.id, isUploaded: $0.storagePath != nil, hasUnsentPhoto: $0.needsImageSave)
        }
        hasPhoneCopy = !drawings.isEmpty
        contents = AccountContents(
            localChildren: children.count,
            localDrawings: drawings,
            hasCheckedCloud: hasCheckedCloud
        )
        guard stage == .warning else { return }

        let childIDs = Set(children.map(\.id))
        Task {
            guard let family = try? await supabaseService.fetchFamily(accountID: accountID),
                  let wallpapers = try? await supabaseService.countWallpapers(),
                  self.accountID == accountID else { return }
            contents = AccountContents(
                localChildren: childIDs,
                localDrawings: drawings,
                cloudChildren: Set(family.children.map(\.id)),
                cloudDrawings: Set(family.artworks.map(\.id)),
                wallpapers: wallpapers
            )
        }
    }

    // MARK: - Deleting

    func delete(authService: AuthService, restoreViewModel: RestoreViewModel) async {
        guard let accountID, let stage, [.warning, .noConnection, .notConfirmed].contains(stage) else { return }
        self.stage = .deleting
        // A quick answer would otherwise flash past before it can be read.
        async let minimumTime: Void? = try? Task.sleep(for: .seconds(1.2))

        // Anything still running could put files back after they are deleted.
        await stopWork(restoreViewModel)
        let askedBefore = AccountDeletionRecord.wasRequested(accountID)
        do {
            try await supabaseService.deleteAccount(id: accountID) {
                AccountDeletionRecord.markRequested(accountID)
            }
            await minimumTime
            await leave(accountID, authService: authService)
        } catch {
            await minimumTime
            switch AccountDeletionPolicy.problem(for: error, askedBefore: askedBefore) {
            case .nothingDeleted:
                AccountDeletionRecord.forgetRequest(accountID)
                self.stage = .noConnection
            case .notConfirmed:
                self.stage = .notConfirmed
            case .signInExpired:
                // Remembered so the next launch can offer this again.
                AccountDeletionRecord.markRequested(accountID)
                expiredAccountID = accountID
                self.stage = .signInExpired
            }
        }
    }

    /// Clears the phone without claiming anything about the account. `minimumTime` lets the
    /// drawings leave the fridge first.
    func removeCopy(
        authService: AuthService,
        restoreViewModel: RestoreViewModel,
        minimumTime: Duration
    ) async {
        guard let accountID, stage == .signInExpired else { return }
        stage = .removing
        async let pause: Void? = try? Task.sleep(for: minimumTime)
        await stopWork(restoreViewModel)
        await pause
        await leave(accountID, authService: authService)
    }

    private func stopWork(_ restoreViewModel: RestoreViewModel) async {
        hasStoppedWork = true
        await restoreViewModel.stop()
        await ChildrenViewModel.stopSaves()
        await CaptureViewModel.stopAllUploads()
    }

    // MARK: - Clearing the phone

    private func leave(_ accountID: UUID, authService: AuthService) async {
        // Recorded first, so closing the app from here on still clears the phone.
        AccountDeletionRecord.markToErase(accountID)
        expiredAccountID = nil
        hasStoppedWork = false
        returnsToSettings = false
        await authService.signOut()
        stage = .done
        // Let the family's screens close before their data goes.
        try? await Task.sleep(for: .milliseconds(300))
        Self.eraseMarkedCopies()
    }

    /// Finishes clearing the phone if the app closed, or a file couldn't be removed, last time.
    static func finishErasing(authService: AuthService) async {
        let accounts = AccountDeletionRecord.accountsToErase
        guard !accounts.isEmpty else { return }
        if let current = SupabaseService.shared.savedAccountID, accounts.contains(current) {
            await authService.signOut()
        }
        eraseMarkedCopies()
    }

    private static func eraseMarkedCopies() {
        for id in AccountDeletionRecord.accountsToErase {
            guard (try? AccountStores.erase(id)) != nil else { continue }
            RestoreViewModel.forget(id)
            AccountDeletionRecord.markErased(id)
        }
        // Downloaded wallpapers and photos being shown before they were saved.
        let temporary = FileManager.default.temporaryDirectory
        for item in (try? FileManager.default.contentsOfDirectory(at: temporary, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: item)
        }
        URLCache.shared.removeAllCachedResponses()

        UserDefaults.standard.set(false, forKey: "memoryNotificationsEnabled")
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["daily-memory-reminder"])
    }
}
