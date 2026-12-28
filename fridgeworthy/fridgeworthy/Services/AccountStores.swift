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

        let schema = Schema([
            UserProfile.self,
            Child.self,
            Artwork.self,
            StyleTemplate.self,
            Wallpaper.self,
            GenerationJob.self,
        ])
        let fileName = AccountStorePolicy.fileName(for: owner, sharedFileOwner: sharedFileOwner)
        let configuration = ModelConfiguration(schema: schema, url: folder.appendingPathComponent(fileName))
        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            containers[owner] = container
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }
}
