import Foundation
import SwiftData

/// Opens a separate local store for each account. Signing out leaves the file in place, so
/// drawings that are still waiting to upload are there at the next sign-in.
@MainActor
enum AccountStores {
    private static let sharedFileOwnerKey = "sharedStoreOwner"
    private static var containers: [LocalStoreOwner: ModelContainer] = [:]

    static func container(for owner: LocalStoreOwner) -> ModelContainer {
        if let container = containers[owner] { return container }

        do {
            return try openContainer(for: owner)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }

    private static func openContainer(for owner: LocalStoreOwner) throws -> ModelContainer {
        if let container = containers[owner] { return container }

        let file = storeFile(for: owner)
        let schema = Schema([
            UserProfile.self,
            Child.self,
            Artwork.self,
            StyleTemplate.self,
            Wallpaper.self,
            GenerationJob.self,
        ])
        let configuration = ModelConfiguration(schema: schema, url: file)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        containers[owner] = container
        return container
    }

    private static func storeFile(for owner: LocalStoreOwner) -> URL {
        let folder = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let sharedFile = folder.appendingPathComponent(AccountStorePolicy.sharedFileName)

        let recorded = UserDefaults.standard.string(forKey: sharedFileOwnerKey).flatMap(UUID.init)
        let sharedFileOwner = AccountStorePolicy.sharedFileOwner(
            recorded: recorded,
            opening: owner,
            sharedFileExists: FileManager.default.fileExists(atPath: sharedFile.path)
        )
        if recorded == nil, let sharedFileOwner {
            UserDefaults.standard.set(sharedFileOwner.uuidString, forKey: sharedFileOwnerKey)
        }

        return folder.appendingPathComponent(AccountStorePolicy.fileName(for: owner, sharedFileOwner: sharedFileOwner))
    }

    static func hasCopy(of accountID: UUID) -> Bool {
        FileManager.default.fileExists(atPath: storeFile(for: .account(accountID)).path)
    }

    /// Removes one account's photos and store from the phone. The photos are found through that
    /// account's own store, so another account's stay. The store goes last: if anything fails,
    /// it is still there to find the rest next time.
    static func erase(_ accountID: UUID) throws {
        let owner = LocalStoreOwner.account(accountID)
        let file = storeFile(for: owner)
        if FileManager.default.fileExists(atPath: file.path) {
            let context = try openContainer(for: owner).mainContext
            let photos = try context.fetch(FetchDescriptor<Artwork>())
                .flatMap { [$0.localImagePath, $0.originalLocalImagePath] }
                + context.fetch(FetchDescriptor<Wallpaper>()).map(\.localImagePath)
            for name in photos.compactMap({ $0 }) where !name.isEmpty {
                try removeIfPresent(URL.documentsDirectory.appendingPathComponent(name))
            }
        }
        containers[owner] = nil
        for suffix in ["-shm", "-wal", ""] {
            try removeIfPresent(URL(fileURLWithPath: file.path + suffix))
        }
        if UserDefaults.standard.string(forKey: sharedFileOwnerKey) == accountID.uuidString {
            UserDefaults.standard.removeObject(forKey: sharedFileOwnerKey)
        }
    }

    private static func removeIfPresent(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }
}
