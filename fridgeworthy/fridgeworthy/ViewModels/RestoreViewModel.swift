import Foundation
import ImageIO
import SwiftData

/// Brings an account's children and drawings back from the cloud. It only adds what the phone
/// is missing, so anything already here stays as it is.
@MainActor
@Observable
final class RestoreViewModel {
    private(set) var isChecking = true
    private(set) var checkFailed = false
    private(set) var hasEverChecked = false
    private(set) var isDownloading = false
    private(set) var downloaded = 0
    private(set) var downloadTotal = 0
    private(set) var waiting = 0

    private var accountID: UUID?
    private var task: Task<Void, Never>?
    private let supabaseService = SupabaseService.shared
    private static let checkedAccountsKey = "restoreCheckedAccounts"

    func homeNotice(hasChildren: Bool) -> RestorePolicy.HomeNotice? {
        RestorePolicy.homeNotice(
            isChecking: isChecking,
            checkFailed: checkFailed,
            hasEverChecked: hasEverChecked,
            hasChildren: hasChildren,
            downloaded: downloaded,
            downloadTotal: downloadTotal,
            isDownloading: isDownloading,
            waiting: waiting
        )
    }

    /// Stops work for the previous account and starts on this one.
    func open(_ owner: LocalStoreOwner?) {
        task?.cancel()
        task = nil
        accountID = nil
        isChecking = true
        checkFailed = false
        isDownloading = false
        downloaded = 0
        downloadTotal = 0
        waiting = 0

        switch owner {
        case .account(let id):
            accountID = id
            hasEverChecked = checkedAccounts.contains(id.uuidString)
            start()
        case .preview:
            hasEverChecked = true
            isChecking = false
        case nil:
            break
        }
    }

    func start() {
        guard task == nil, let accountID else { return }
        isChecking = true
        checkFailed = false
        task = Task {
            await restore(accountID: accountID)
            if !Task.isCancelled { task = nil }
        }
    }

    /// Stops and waits, so no photo can still be written to the phone.
    func stop() async {
        let running = task
        open(nil)
        await running?.value
    }

    /// As if this account had never been restored here.
    static func forget(_ accountID: UUID) {
        let others = (UserDefaults.standard.stringArray(forKey: checkedAccountsKey) ?? [])
            .filter { $0 != accountID.uuidString }
        UserDefaults.standard.set(others, forKey: checkedAccountsKey)
    }

    /// Checks again, or waits for the check that is already running.
    func refresh() async {
        start()
        await task?.value
    }

    private func restore(accountID: UUID) async {
        let context = AccountStores.container(for: .account(accountID)).mainContext
        do {
            let childrenBefore = try Set(context.fetch(FetchDescriptor<Child>()).map(\.id))
            let artworksBefore = try Set(context.fetch(FetchDescriptor<Artwork>()).map(\.id))
            let family = try await supabaseService.fetchFamily(accountID: accountID)
            try Task.checkCancellation()
            let unreadable = try merge(
                family,
                childrenBefore: childrenBefore,
                artworksBefore: artworksBefore,
                into: context
            )
            hasEverChecked = true
            UserDefaults.standard.set(
                Array(checkedAccounts.union([accountID.uuidString])),
                forKey: Self.checkedAccountsKey
            )
            isChecking = false
            await downloadImages(in: context)
            guard !Task.isCancelled else { return }
            waiting = drawingsNeedingImages(in: context).count + unreadable
        } catch {
            guard !Task.isCancelled else { return }
            context.rollback()
            checkFailed = true
            isChecking = false
            waiting = drawingsNeedingImages(in: context).count
        }
    }

    /// Adds missing records in one save. Returns how many drawings couldn't be read.
    private func merge(
        _ family: CloudFamily,
        childrenBefore: Set<UUID>,
        artworksBefore: Set<UUID>,
        into context: ModelContext
    ) throws -> Int {
        // Keep unsaved edits out of reach of the rollback if this save fails.
        try context.save()

        var children = try Dictionary(
            context.fetch(FetchDescriptor<Child>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let newChildren = RestorePolicy.missing(
            cloud: family.children.map(\.id),
            beforeFetch: childrenBefore,
            now: Set(children.keys)
        )
        for row in family.children where newChildren.contains(row.id) && children[row.id] == nil {
            let child = Child(
                id: row.id,
                name: row.name,
                avatarEmoji: row.avatarEmoji,
                colorIndex: row.colorIndex,
                createdAt: ArtworkTimestamp.parse(row.createdAt) ?? Date()
            )
            child.needsCloudSave = false
            context.insert(child)
            children[row.id] = child
        }

        var artworks = try Dictionary(
            context.fetch(FetchDescriptor<Artwork>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let newArtworks = RestorePolicy.missing(
            cloud: family.artworks.map(\.id),
            beforeFetch: artworksBefore,
            now: Set(artworks.keys)
        )
        var unreadable = 0
        for row in family.artworks {
            if let existing = artworks[row.id] {
                // Uploaded, but the app closed before noting where.
                if existing.storagePath == nil {
                    existing.storagePath = row.storagePath
                    existing.originalStoragePath = row.originalStoragePath
                }
                continue
            }
            // The child is missing here if the parent deleted them during the fetch.
            guard newArtworks.contains(row.id), let child = children[row.childID] else { continue }
            guard let createdAt = row.parsedCreatedAt else {
                unreadable += 1
                continue
            }
            let artwork = Artwork(
                id: row.id,
                title: row.title.flatMap { $0.isEmpty ? nil : $0 },
                artworkDescription: row.description.flatMap { $0.isEmpty ? nil : $0 },
                localImagePath: "",
                storagePath: row.storagePath,
                originalStoragePath: row.originalStoragePath,
                createdAt: createdAt
            )
            context.insert(artwork)
            artwork.child = child
            artworks[row.id] = artwork
        }
        try context.save()
        return unreadable
    }

    // MARK: - Images

    private func downloadImages(in context: ModelContext) async {
        let queue = drawingsNeedingImages(in: context)
        guard !queue.isEmpty else { return }
        downloaded = 0
        downloadTotal = queue.count
        isDownloading = true
        defer { if !Task.isCancelled { isDownloading = false } }

        await withTaskGroup(of: DownloadResult.self) { group in
            var next = queue.makeIterator()
            for _ in 0..<2 {
                if let artwork = next.next() {
                    group.addTask { await self.download(artwork, context: context) }
                }
            }
            var isOffline = false
            for await result in group {
                guard !Task.isCancelled else { return }
                if result == .saved { downloaded += 1 }
                // Without a connection the rest would fail too, one slow timeout at a time.
                if result == .offline { isOffline = true }
                if !isOffline, let artwork = next.next() {
                    group.addTask { await self.download(artwork, context: context) }
                }
            }
        }
    }

    private enum DownloadResult { case saved, offline, failed }

    private func download(_ artwork: Artwork, context: ModelContext) async -> DownloadResult {
        guard artwork.modelContext != nil, let storagePath = artwork.storagePath else { return .failed }
        let previousLocalPath = artwork.localImagePath
        do {
            let data = try await supabaseService.downloadArtwork(path: storagePath)
            let filename = try await Self.saveImage(data, extension: (storagePath as NSString).pathExtension)
            // Deleted or replaced while this was downloading: that choice wins.
            guard !Task.isCancelled,
                  artwork.modelContext != nil,
                  artwork.storagePath == storagePath,
                  artwork.localImagePath == previousLocalPath else {
                try? FileManager.default.removeItem(at: URL.documentsDirectory.appendingPathComponent(filename))
                return .failed
            }
            artwork.localImagePath = filename
            // The phone's own replacement, if there was one, is gone.
            artwork.needsImageSave = false
            try context.save()
            return .saved
        } catch {
            return error is URLError ? .offline : .failed
        }
    }

    /// Checks that the file really is an image before keeping it.
    @concurrent
    private nonisolated static func saveImage(_ data: Data, extension fileExtension: String) async throws -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let filename = "\(UUID().uuidString)-prepared.\(fileExtension.isEmpty ? "jpg" : fileExtension)"
        try data.write(to: URL.documentsDirectory.appendingPathComponent(filename), options: .atomic)
        return filename
    }

    private func drawingsNeedingImages(in context: ModelContext) -> [Artwork] {
        let artworks = (try? context.fetch(FetchDescriptor<Artwork>())) ?? []
        let files = (try? FileManager.default.contentsOfDirectory(atPath: URL.documentsDirectory.path)) ?? []
        let byID = Dictionary(artworks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return RestorePolicy.needingImages(
            artworks.map {
                .init(
                    id: $0.id,
                    storagePath: $0.storagePath,
                    localImagePath: $0.localImagePath,
                    createdAt: $0.createdAt
                )
            },
            existingFiles: Set(files)
        ).compactMap { byID[$0] }
    }

    private var checkedAccounts: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Self.checkedAccountsKey) ?? [])
    }
}
