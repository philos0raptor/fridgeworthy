import UIKit
import SwiftData

@MainActor
@Observable
final class CaptureViewModel {
    var selectedImage: UIImage?
    var processedImage: UIImage?
    var paperCorners: PaperCorners?
    var detectionUncertain = false
    var isAdjustingCorners = false
    var hasChosenPreparation = false
    var isProcessing = false
    var isUploading = false
    var showBeforeAfter = false
    var errorMessage: String?
    var uploadError: String?
    /// Set when the AI description call fails. Non-blocking: the artwork still saved.
    var descriptionError: String?

    private let preparationService = ArtworkPreparationService()
    private var processingImage: UIImage?
    var imageForCornerEditing: UIImage? { processingImage }
    private var originalImageData: Data?
    private var pendingArtwork: Artwork?
    private let supabaseService = SupabaseService.shared
    private static var memoryUploadTasks: [UUID: Task<Void, Never>] = [:]
    private static var noteTasks: [UUID: Task<Void, Never>] = [:]

    /// Inserts a daily-memory photo locally before starting its remote upload.
    /// A failed upload never removes the keepsake from the family calendar.
    func saveMemoryImage(
        _ photo: PendingArtworkPhoto,
        note: String,
        date: Date,
        child: Child,
        context: ModelContext
    ) async -> Bool {
        guard let originalData = ArtworkImageEncoder.strippingLocation(from: photo.originalData),
              let preparedData = ArtworkImageEncoder.preparedJPEG(from: photo.preparedImage) else {
            uploadError = "Couldn't prepare this photo. Please try another one."
            return false
        }
        let filename = "\(UUID().uuidString)-prepared.jpg"
        let sourceType = Self.sourceFormat(for: originalData)
        let originalFilename = "\(UUID().uuidString)-original.\(sourceType.extension)"
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileURL = documentsURL.appendingPathComponent(filename)
        let originalURL = documentsURL.appendingPathComponent(originalFilename)

        do {
            try originalData.write(to: originalURL, options: .atomic)
            try preparedData.write(to: fileURL, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: fileURL)
            uploadError = "Failed to save image locally"
            return false
        }

        let artwork = Artwork(
            title: DailyNote.stored(note),
            localImagePath: filename,
            originalLocalImagePath: originalFilename,
            backgroundRemoved: false,
            createdAt: date
        )
        artwork.child = child
        context.insert(artwork)
        try? context.save()

        let uploadTask = Task {
            defer { Self.memoryUploadTasks[artwork.id] = nil }
            do {
                try await supabaseService.ensureChildExists(id: child.id, name: child.name)
                let originalStoragePath = try await supabaseService.uploadArtwork(
                    imageData: originalData,
                    childID: child.id,
                    contentType: sourceType.mime,
                    fileExtension: sourceType.extension
                )
                artwork.originalStoragePath = originalStoragePath
                let storagePath = try await supabaseService.uploadArtwork(
                    imageData: preparedData,
                    childID: child.id
                )
                _ = try await supabaseService.insertArtwork(
                    id: artwork.id,
                    childID: child.id,
                    storagePath: storagePath,
                    originalStoragePath: originalStoragePath,
                    title: artwork.title,
                    createdAt: date
                )
                artwork.storagePath = storagePath
                Self.sendNote(of: artwork)
                artwork.remoteImageURL = try await supabaseService.signedArtworkURL(path: storagePath)

                do {
                    artwork.artworkDescription = try await supabaseService.describeArtwork(artworkID: artwork.id)
                } catch {
                    descriptionError = error.localizedDescription
                }
            } catch {
                uploadError = error.localizedDescription
            }
        }
        Self.memoryUploadTasks[artwork.id] = uploadTask

        return true
    }

    /// Stops every upload. The photos and notes stay on the phone and retry later.
    static func cancelUploads() {
        for task in memoryUploadTasks.values { task.cancel() }
        for task in noteTasks.values { task.cancel() }
    }

    /// Stops these uploads and waits until none can still write to the cloud.
    static func stopUploads(for artworkIDs: [UUID]) async {
        let tasks = artworkIDs.compactMap { memoryUploadTasks[$0] }
        for task in tasks { task.cancel() }
        for task in tasks { await task.value }
    }

    /// Uploads every waiting photo and returns how many still have no cloud copy.
    func uploadPendingMemoryImages(_ artworks: [Artwork], context: ModelContext) async -> Int {
        retryUnuploadedMemoryImages(artworks, context: context)
        // Includes replacements still in flight, so generation never uses the old photo.
        for artwork in artworks {
            await Self.memoryUploadTasks[artwork.id]?.value
        }
        return artworks.filter { $0.storagePath == nil }.count
    }

    /// Resume a local keepsake whose cloud row was rejected or interrupted.
    func retryUnuploadedMemoryImages(_ artworks: [Artwork], context: ModelContext) {
        for artwork in artworks where artwork.storagePath == nil {
            guard Self.memoryUploadTasks[artwork.id] == nil,
                  let child = artwork.child else { continue }
            // Artwork from before originals were kept has only its prepared copy.
            let originalFile = artwork.originalLocalImagePath ?? artwork.localImagePath

            let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let originalURL = documentsURL.appendingPathComponent(originalFile)
            let preparedURL = documentsURL.appendingPathComponent(artwork.localImagePath)
            // Photos saved by older versions may still hold a location or an oversized PNG.
            guard let savedOriginal = try? Data(contentsOf: originalURL),
                  let originalData = ArtworkImageEncoder.strippingLocation(from: savedOriginal),
                  let preparedImage = UIImage(contentsOfFile: preparedURL.path),
                  let preparedData = Self.uploadablePreparedData(preparedImage, at: preparedURL) else { continue }
            let sourceType = Self.sourceFormat(for: originalData)

            let uploadTask = Task {
                defer { Self.memoryUploadTasks[artwork.id] = nil }
                do {
                    try await supabaseService.ensureChildExists(id: child.id, name: child.name)
                    let originalPath = try await supabaseService.uploadArtwork(
                        imageData: originalData,
                        childID: child.id,
                        contentType: sourceType.mime,
                        fileExtension: sourceType.extension
                    )
                    let preparedPath = try await supabaseService.uploadArtwork(
                        imageData: preparedData,
                        childID: child.id
                    )
                    _ = try await supabaseService.insertArtwork(
                        id: artwork.id,
                        childID: child.id,
                        storagePath: preparedPath,
                        originalStoragePath: originalPath,
                        title: artwork.title,
                        createdAt: artwork.createdAt
                    )
                    artwork.originalStoragePath = originalPath
                    artwork.storagePath = preparedPath
                    Self.sendNote(of: artwork)
                    artwork.remoteImageURL = try? await supabaseService.signedArtworkURL(path: preparedPath)
                    try? context.save()
                    artwork.artworkDescription = try? await supabaseService.describeArtwork(artworkID: artwork.id)
                } catch {
                    uploadError = error.localizedDescription
                }
            }
            Self.memoryUploadTasks[artwork.id] = uploadTask
        }
    }

    /// Replaces one photo while preserving its child, date, ID, and note.
    func replaceMemoryImage(
        _ photo: PendingArtworkPhoto,
        for artwork: Artwork,
        context: ModelContext
    ) async -> Bool {
        await Self.memoryUploadTasks[artwork.id]?.value

        guard let originalData = ArtworkImageEncoder.strippingLocation(from: photo.originalData),
              let preparedData = ArtworkImageEncoder.preparedJPEG(from: photo.preparedImage) else {
            uploadError = "Couldn't prepare the replacement photo."
            return false
        }

        let sourceType = Self.sourceFormat(for: originalData)
        let preparedFilename = "\(UUID().uuidString)-prepared.jpg"
        let originalFilename = "\(UUID().uuidString)-original.\(sourceType.extension)"
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let preparedURL = documentsURL.appendingPathComponent(preparedFilename)
        let originalURL = documentsURL.appendingPathComponent(originalFilename)
        let previousLocalPaths = [artwork.localImagePath, artwork.originalLocalImagePath].compactMap { $0 }
        let previousRemotePaths = [artwork.storagePath, artwork.originalStoragePath].compactMap { $0 }

        do {
            try originalData.write(to: originalURL, options: .atomic)
            try preparedData.write(to: preparedURL, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: originalURL)
            try? FileManager.default.removeItem(at: preparedURL)
            uploadError = "Couldn't save the replacement photo."
            return false
        }

        artwork.localImagePath = preparedFilename
        artwork.originalLocalImagePath = originalFilename
        artwork.artworkDescription = nil
        do {
            try context.save()
        } catch {
            context.rollback()
            try? FileManager.default.removeItem(at: originalURL)
            try? FileManager.default.removeItem(at: preparedURL)
            uploadError = error.localizedDescription
            return false
        }
        for path in previousLocalPaths where !path.isEmpty {
            try? FileManager.default.removeItem(at: documentsURL.appendingPathComponent(path))
        }

        guard let child = artwork.child else { return true }
        let uploadTask = Task {
            defer { Self.memoryUploadTasks[artwork.id] = nil }
            var newPaths: [String] = []
            do {
                try await supabaseService.ensureChildExists(id: child.id, name: child.name)
                let originalPath = try await supabaseService.uploadArtwork(
                    imageData: originalData,
                    childID: child.id,
                    contentType: sourceType.mime,
                    fileExtension: sourceType.extension
                )
                newPaths.append(originalPath)
                let preparedPath = try await supabaseService.uploadArtwork(
                    imageData: preparedData,
                    childID: child.id
                )
                newPaths.append(preparedPath)
                if artwork.storagePath == nil {
                    _ = try await supabaseService.insertArtwork(
                        id: artwork.id,
                        childID: child.id,
                        storagePath: preparedPath,
                        originalStoragePath: originalPath,
                        title: artwork.title,
                        createdAt: artwork.createdAt
                    )
                } else {
                    try await supabaseService.updateArtworkImages(
                        id: artwork.id,
                        preparedPath: preparedPath,
                        originalPath: originalPath
                    )
                }
                newPaths.removeAll()
                artwork.originalStoragePath = originalPath
                artwork.storagePath = preparedPath
                Self.sendNote(of: artwork)
                artwork.remoteImageURL = try? await supabaseService.signedArtworkURL(path: preparedPath)
                try? context.save()
                try? await supabaseService.removeArtworkFiles(paths: previousRemotePaths)
                artwork.artworkDescription = try? await supabaseService.describeArtwork(artworkID: artwork.id)
            } catch {
                try? await supabaseService.removeArtworkFiles(paths: newPaths)
                uploadError = error.localizedDescription
            }
        }
        Self.memoryUploadTasks[artwork.id] = uploadTask
        return true
    }

    /// Removes a single photo. The day entry vanishes naturally when it was the last photo.
    func deleteMemoryImage(_ artwork: Artwork, context: ModelContext) async -> Bool {
        await Self.memoryUploadTasks[artwork.id]?.value
        if artwork.storagePath != nil {
            do {
                try await supabaseService.deleteArtwork(id: artwork.id)
            } catch {
                uploadError = error.localizedDescription
                return false
            }
        }

        let remotePaths = [artwork.storagePath, artwork.originalStoragePath].compactMap { $0 }
        do {
            try await supabaseService.removeArtworkFiles(paths: remotePaths)
        } catch {
            uploadError = "The photo was removed, but its cloud files could not be cleaned up: \(error.localizedDescription)"
        }

        let localPaths = [artwork.localImagePath, artwork.originalLocalImagePath].compactMap { $0 }
        context.delete(artwork)
        do {
            try context.save()
        } catch {
            context.rollback()
            uploadError = error.localizedDescription
            return false
        }
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        for path in localPaths where !path.isEmpty {
            try? FileManager.default.removeItem(at: documentsURL.appendingPathComponent(path))
        }
        return true
    }

    /// Saves one child's note for a day on each of that child's drawings.
    func updateMemoryNote(_ note: String, for artworks: [Artwork], context: ModelContext) {
        let storedNote = DailyNote.stored(note)
        for artwork in artworks where artwork.title != storedNote {
            artwork.title = storedNote
            artwork.needsNoteSave = true
        }
        try? context.save()
        for artwork in artworks { Self.sendNote(of: artwork) }
    }

    /// Sends an edited note after any earlier one for the same drawing. A failure leaves it
    /// marked for the next launch. A drawing still uploading sends its note once it is there.
    private static func sendNote(of artwork: Artwork) {
        guard artwork.needsNoteSave, artwork.storagePath != nil else { return }
        let id = artwork.id
        let previous = noteTasks[id]
        noteTasks[id] = Task {
            await previous?.value
            guard !Task.isCancelled, artwork.modelContext != nil, artwork.needsNoteSave else { return }
            let note = artwork.title
            guard (try? await SupabaseService.shared.updateArtworkTitle(id: id, title: note)) == true,
                  !Task.isCancelled,
                  // Edited again while this was sending: the newer note still has to go.
                  artwork.modelContext != nil, artwork.title == note else { return }
            artwork.needsNoteSave = false
            try? artwork.modelContext?.save()
        }
    }

    static func sendWaitingNotes(context: ModelContext) {
        let waiting = FetchDescriptor<Artwork>(predicate: #Predicate { $0.needsNoteSave })
        for artwork in (try? context.fetch(waiting)) ?? [] { sendNote(of: artwork) }
    }

    func processImage(_ image: UIImage, originalData: Data? = nil) async {
        selectedImage = image
        originalImageData = originalData ?? image.jpegData(compressionQuality: 0.95)
        processingImage = preparationService.orientedForProcessing(image)
        processedImage = nil
        paperCorners = nil
        hasChosenPreparation = false
        detectionUncertain = false
        isAdjustingCorners = false
        isProcessing = true
        errorMessage = nil

        do {
            if let processingImage, let detection = try preparationService.detect(in: processingImage) {
                paperCorners = detection.corners
                detectionUncertain = !detection.isConfident
                if detection.isConfident {
                    processedImage = try preparationService.prepare(processingImage, corners: detection.corners)
                    hasChosenPreparation = true
                }
            } else {
                paperCorners = .inset
                detectionUncertain = true
            }
        } catch {
            paperCorners = .inset
            detectionUncertain = true
        }

        showBeforeAfter = true
        isProcessing = false
    }

    func prepareWithAdjustedCorners() {
        guard let processingImage, let paperCorners else { return }
        do {
            processedImage = try preparationService.prepare(processingImage, corners: paperCorners)
            hasChosenPreparation = true
            isAdjustingCorners = false
            errorMessage = nil
        } catch {
            errorMessage = "Please move the corners onto the paper before continuing."
        }
    }

    func keepOriginal() {
        processedImage = selectedImage
        hasChosenPreparation = true
        isAdjustingCorners = false
    }

    /// Saves artwork locally and uploads to Supabase. Awaits upload completion.
    /// Returns true on success so the caller can navigate away.
    func saveArtwork(for child: Child, context: ModelContext) async -> Bool {
        guard hasChosenPreparation, let image = processedImage,
              let sourceData = originalImageData else { return false }
        guard let originalData = ArtworkImageEncoder.strippingLocation(from: sourceData),
              let preparedData = ArtworkImageEncoder.preparedJPEG(from: image) else {
            uploadError = "Couldn't prepare this photo. Please try another one."
            return false
        }

        // The source is written first; a prepared image can never be the only local copy.
        let sourceType = Self.sourceFormat(for: originalData)
        let originalFilename = pendingArtwork?.originalLocalImagePath ?? "\(UUID().uuidString)-original.\(sourceType.extension)"
        let filename = pendingArtwork?.localImagePath ?? "\(UUID().uuidString)-prepared.jpg"
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileURL = documentsURL.appendingPathComponent(filename)
        let originalURL = documentsURL.appendingPathComponent(originalFilename)

        do {
            try originalData.write(to: originalURL, options: .atomic)
            try preparedData.write(to: fileURL, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: fileURL)
            uploadError = "Failed to save image locally"
            return false
        }

        let artwork: Artwork
        if let pendingArtwork {
            artwork = pendingArtwork
            artwork.localImagePath = filename
            artwork.originalLocalImagePath = originalFilename
        } else {
            artwork = Artwork(
                localImagePath: filename,
                originalLocalImagePath: originalFilename,
                backgroundRemoved: false
            )
            artwork.child = child
            context.insert(artwork)
            pendingArtwork = artwork
        }
        try? context.save()

        // Upload to Supabase
        isUploading = true
        uploadError = nil

        do {
            try await supabaseService.ensureChildExists(id: child.id, name: child.name)
            let originalStoragePath: String
            if let existing = artwork.originalStoragePath {
                originalStoragePath = existing
            } else {
                originalStoragePath = try await supabaseService.uploadArtwork(
                    imageData: originalData,
                    childID: child.id,
                    contentType: sourceType.mime,
                    fileExtension: sourceType.extension
                )
                artwork.originalStoragePath = originalStoragePath
            }
            let storagePath: String
            if let existing = artwork.storagePath {
                storagePath = existing
            } else {
                storagePath = try await supabaseService.uploadArtwork(imageData: preparedData, childID: child.id)
                artwork.storagePath = storagePath
            }
            _ = try await supabaseService.insertArtwork(
                id: artwork.id,
                childID: child.id,
                storagePath: storagePath,
                originalStoragePath: originalStoragePath,
                title: artwork.title,
                createdAt: artwork.createdAt
            )

            artwork.remoteImageURL = try? await supabaseService.signedArtworkURL(path: storagePath)
            try? context.save()
            pendingArtwork = nil

            // Fire AI description in background (non-blocking)
            let artworkID = artwork.id
            Task.detached { @MainActor in
                do {
                    artwork.artworkDescription = try await self.supabaseService.describeArtwork(artworkID: artworkID)
                } catch {
                    // Not fatal — the artwork is saved either way. But a swallowed failure
                    // here leaves `description` null, and generate-wallpaper then falls back
                    // to "colorful children's drawing" for every prompt, which looks like
                    // mediocre output rather than a broken call.
                    self.descriptionError = error.localizedDescription
                }
            }

            isUploading = false
            return true
        } catch {
            uploadError = error.localizedDescription
            isUploading = false
            return false
        }
    }

    func reset() {
        selectedImage = nil
        processedImage = nil
        processingImage = nil
        originalImageData = nil
        paperCorners = nil
        detectionUncertain = false
        isAdjustingCorners = false
        hasChosenPreparation = false
        pendingArtwork = nil
        showBeforeAfter = false
        errorMessage = nil
        uploadError = nil
        isUploading = false
    }

    /// Reuses a file this version already prepared, to avoid recompressing it.
    private static func uploadablePreparedData(_ image: UIImage, at url: URL) -> Data? {
        if url.pathExtension == "jpg", let data = try? Data(contentsOf: url),
           data.count <= ArtworkImageEncoder.maxBytes {
            return data
        }
        return ArtworkImageEncoder.preparedJPEG(from: image)
    }

    private static func sourceFormat(for data: Data) -> (extension: String, mime: String) {
        let bytes = [UInt8](data.prefix(12))
        if bytes.starts(with: [0xFF, 0xD8]) { return ("jpg", "image/jpeg") }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return ("png", "image/png") }
        if bytes.count >= 12 && ["heic", "heix", "hevc", "hevx"].contains(where: {
            String(bytes: bytes[4..<12], encoding: .ascii)?.contains($0) == true
        }) {
            return ("heic", "image/heic")
        }
        return ("bin", "application/octet-stream")
    }
}
