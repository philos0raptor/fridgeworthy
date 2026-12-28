import Foundation
import SwiftData

@Model
final class Artwork {
    @Attribute(.unique) var id: UUID
    var title: String?
    var artworkDescription: String?
    var localImagePath: String
    /// Unedited source photo, including the original encoded bytes when selected from Photos.
    var originalLocalImagePath: String?
    /// Durable storage object path in the `artworks` bucket. Persist this, not the URL.
    var storagePath: String?
    var originalStoragePath: String?
    /// Signed URL minted from `storagePath`. Expires — treat as a render-time cache,
    /// never as the source of truth.
    var remoteImageURL: String?
    var colorPalette: [String]
    var backgroundRemoved: Bool
    var createdAt: Date
    /// The note was edited here and the cloud may not have it yet.
    var needsNoteSave: Bool = false
    /// The photo was replaced here and the cloud may still have the previous one.
    var needsImageSave: Bool = false
    var needsUpload: Bool { storagePath == nil || needsImageSave }

    var child: Child?

    init(
        id: UUID = UUID(),
        title: String? = nil,
        artworkDescription: String? = nil,
        localImagePath: String,
        originalLocalImagePath: String? = nil,
        storagePath: String? = nil,
        originalStoragePath: String? = nil,
        remoteImageURL: String? = nil,
        colorPalette: [String] = [],
        backgroundRemoved: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.artworkDescription = artworkDescription
        self.localImagePath = localImagePath
        self.originalLocalImagePath = originalLocalImagePath
        self.storagePath = storagePath
        self.originalStoragePath = originalStoragePath
        self.remoteImageURL = remoteImageURL
        self.colorPalette = colorPalette
        self.backgroundRemoved = backgroundRemoved
        self.createdAt = createdAt
    }
}
