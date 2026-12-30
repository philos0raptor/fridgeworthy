import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AuthService.self) private var authService
    @Environment(RevenueCatService.self) private var revenueCatService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var restoreViewModel = RestoreViewModel()
    @State private var deletionViewModel = AccountDeletionViewModel()
    @State private var signInFridge = CGRect.zero
    @State private var hasRestoredSession = false
    @State private var restoredAuthenticatedSession = false
    @State private var showsEntryOverlay = true
    @State private var showsBlankTransition = false
    @State private var revealProgress: CGFloat = 0
    @State private var revealTask: Task<Void, Never>?

    // DEBUG-only local bypass. Never compiled into Release builds.
    //
    // Leave this false. When true, `authService.currentUserID` stays nil, so every
    // Supabase write is rejected by RLS and the upload path is never exercised — the
    // app looks like it works while nothing reaches Postgres. To get a real session,
    // use the "Use email" button, which opens the debug sign-in sheet in DEBUG builds.
    #if DEBUG
    private let debugSkipAuth = false
    #else
    private let debugSkipAuth = false
    #endif

    private var storeOwner: LocalStoreOwner? {
        debugSkipAuth ? .preview : authService.storeOwner
    }

    /// Changes when the account does, or when a cancelled deletion lets syncing start again.
    private struct SyncID: Equatable {
        let owner: LocalStoreOwner?
        let resumeCount: Int
    }

    var body: some View {
        ZStack {
            if let storeOwner {
                MainTabView()
                    .modelContainer(AccountStores.container(for: storeOwner))
                    // A new identity per account, so no screen keeps the previous one's children.
                    .id(storeOwner)
                    .environment(restoreViewModel)
                    .allowsHitTesting(!showsEntryOverlay || debugSkipAuth)
                    .accessibilityHidden((showsEntryOverlay && !debugSkipAuth) || deletionViewModel.stage != nil)
            }

            if showsEntryOverlay && !debugSkipAuth {
                entryOverlay
                    .transition(.opacity)
                    .allowsHitTesting(!authService.isAuthenticated)
                    .accessibilityHidden(authService.isAuthenticated || deletionViewModel.stage != nil)
            }
        }
        // Exactly the screen's size, even when the sign-in screen is taller than a small phone.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .overlay {
            if deletionViewModel.stage != nil {
                AccountDeletionView(signInFridge: signInFridge)
                    .environment(restoreViewModel)
                    .transition(.opacity)
            }
        }
        .environment(deletionViewModel)
        .statusBarHidden(true)
        .task {
            await AccountDeletionViewModel.finishErasing(authService: authService)
            await authService.restoreSession()
            restoredAuthenticatedSession = authService.isAuthenticated
            hasRestoredSession = true
            if authService.isAuthenticated {
                revealProgress = 1
                showsEntryOverlay = false
            }
            deletionViewModel.resumeUnfinished(signedInAs: authService.currentUserID)
            if authService.isAuthenticated, let userID = authService.currentUserID {
                ensureLocalProfile(userID: userID)
                await revenueCatService.checkSubscriptionStatus()
            }
        }
        .onChange(of: authService.isAuthenticated) { _, isAuthenticated in
            guard hasRestoredSession else { return }

            if isAuthenticated {
                if restoredAuthenticatedSession {
                    revealProgress = 1
                    showsEntryOverlay = false
                    return
                }
                revealProgress = 0
                showsBlankTransition = true
                revealTask?.cancel()
                revealTask = Task {
                    try? await Task.sleep(for: .milliseconds(320))
                    guard !Task.isCancelled, authService.isAuthenticated else { return }

                    withAnimation(.easeInOut(duration: reduceMotion ? 0.3 : 1.15)) {
                        revealProgress = 1
                    } completion: {
                        if authService.isAuthenticated {
                            showsEntryOverlay = false
                        }
                    }
                }
            } else {
                revealTask?.cancel()
                revealTask = nil
                restoredAuthenticatedSession = false
                showsBlankTransition = false
                revealProgress = 0
                showsEntryOverlay = true
            }
        }
        .onChange(of: storeOwner) { previous, _ in
            // An upload still running would otherwise continue as the next account.
            if previous != nil { CaptureViewModel.cancelUploads() }
        }
        .task(id: SyncID(owner: storeOwner, resumeCount: deletionViewModel.resumeCount)) {
            restoreViewModel.open(storeOwner)
            guard case .account(let accountID) = storeOwner else { return }
            let context = AccountStores.container(for: .account(accountID)).mainContext
            ChildrenViewModel.saveWaiting(accountID: accountID, context: context)
            CaptureViewModel.sendWaitingNotes(context: context)
            CaptureViewModel.sendWaitingReplacements(context: context)
        }
        .onAppear {
            if debugSkipAuth {
                SeedDataService.seedIfNeeded(modelContext: AccountStores.container(for: .preview).mainContext)
            }
        }
    }

    @ViewBuilder
    private var entryOverlay: some View {
        if showsBlankTransition {
            if reduceMotion {
                FW.Color.paper
                    .ignoresSafeArea()
                    .opacity(1 - revealProgress)
            } else {
                FW.Color.paper
                    .ignoresSafeArea()
                    .mask(SignInDirectionalWarp(progress: revealProgress))
            }
        } else {
            SignInView(fridgeFrame: $signInFridge)
        }
    }

    private func ensureLocalProfile(userID: UUID) {
        let modelContext = AccountStores.container(for: .account(userID)).mainContext
        let userIDString = userID.uuidString
        let descriptor = FetchDescriptor<UserProfile>(
            predicate: #Predicate { $0.supabaseID == userIDString }
        )
        let existing = (try? modelContext.fetch(descriptor)) ?? []
        if existing.isEmpty {
            let profile = UserProfile(supabaseID: userIDString)
            modelContext.insert(profile)
        }
    }
}
