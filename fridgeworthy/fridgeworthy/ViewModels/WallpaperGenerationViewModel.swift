import SwiftData
import UIKit

@MainActor
@Observable
final class WallpaperGenerationViewModel {
    var selectedStyle: StyleTemplate?
    var generationStatus: GenerationStatus = .pending
    /// The finished wallpaper, downloaded so it can be shown, saved and shared as an image.
    /// Its link is private and expires, so the link itself is never shared.
    var wallpaperImage: UIImage?
    var wallpaperFileURL: URL?
    var downloadError: String?
    var isGenerating = false
    var errorMessage: String?

    private let supabaseService = SupabaseService.shared
    private let artworkUploader = CaptureViewModel()
    private var finishedJobID: UUID?
    private var pollingTask: Task<Void, Never>?

    func generate(for child: Child, style: StyleTemplate, period: ArtworkPeriod? = nil, authService: AuthService, context: ModelContext) {
        guard authService.currentUserID != nil else {
            errorMessage = "Sign in with email or Apple to generate a wallpaper. Preview mode does not upload artwork."
            generationStatus = .failed
            isGenerating = false
            return
        }
        isGenerating = true
        generationStatus = .processing
        errorMessage = nil
        wallpaperImage = nil
        wallpaperFileURL = nil
        downloadError = nil

        pollingTask = Task {
            do {
                let localArtworks = child.artworks.filter { period?.contains($0.createdAt) ?? true }
                if localArtworks.contains(where: { $0.storagePath == nil }) {
                    // A row can exist remotely when only the reply to its insert was lost.
                    let uploaded = try await supabaseService.fetchArtworks(childID: child.id)
                    for artwork in localArtworks where artwork.storagePath == nil {
                        guard let remote = uploaded.first(where: { $0.id == artwork.id }) else { continue }
                        artwork.storagePath = remote.storagePath
                        artwork.originalStoragePath = remote.originalStoragePath
                    }
                }
                let remaining = await artworkUploader.uploadPendingMemoryImages(localArtworks, context: context)
                try Task.checkCancellation()
                if let message = WallpaperArtworkPolicy.uploadFailureMessage(remaining: remaining) {
                    errorMessage = message
                    generationStatus = .failed
                    isGenerating = false
                    return
                }

                let remoteChildren = try await supabaseService.fetchChildren()
                guard remoteChildren.contains(where: { $0.id == child.id }) else {
                    errorMessage = "This child was saved in preview mode. Add the child again after signing in, then upload artwork for the wallpaper."
                    generationStatus = .failed
                    isGenerating = false
                    return
                }
                let remoteArtworks = try await supabaseService.fetchArtworks(childID: child.id)
                let hasArtworkInPeriod = remoteArtworks.contains { artwork in
                    guard let date = artwork.parsedCreatedAt else { return false }
                    return period?.contains(date) ?? true
                }
                guard hasArtworkInPeriod else {
                    errorMessage = "Upload artwork for this child and period before generating a wallpaper. Preview artwork stays on this device."
                    generationStatus = .failed
                    isGenerating = false
                    return
                }
                try Task.checkCancellation()
                let jobID = try await supabaseService.generateWallpaper(
                    childID: child.id,
                    styleSlug: style.slug,
                    period: period
                )

                let job = GenerationJob(
                    styleTemplateID: style.id,
                    artworkIDs: child.artworks.filter { period?.contains($0.createdAt) ?? true }.map(\.id)
                )
                job.status = .processing
                context.insert(job)

                await pollForCompletion(jobID: jobID, job: job, child: child, style: style, context: context)
            } catch {
                if !Task.isCancelled {
                    errorMessage = error.localizedDescription
                    generationStatus = .failed
                    isGenerating = false
                }
            }
        }
    }

    /// A poll can fail transiently — a dropped connection, a momentary 5xx. Retrying is
    /// right. But retrying *forever* is what turned a permanent failure into a silent
    /// two-minute wait, so give up once the failures stop looking transient.
    private static let maxConsecutivePollFailures = 3

    private func pollForCompletion(jobID: UUID, job: GenerationJob, child: Child, style: StyleTemplate, context: ModelContext) async {
        let maxAttempts = 180
        var consecutiveFailures = 0

        for _ in 0..<maxAttempts {
            guard !Task.isCancelled else {
                generationStatus = .pending
                isGenerating = false
                return
            }

            try? await Task.sleep(for: .seconds(2))

            guard !Task.isCancelled else {
                generationStatus = .pending
                isGenerating = false
                return
            }

            do {
                let status = try await supabaseService.pollWallpaperStatus(jobID: jobID)
                consecutiveFailures = 0

                if status.status == "complete" {
                    finishedJobID = jobID
                    generationStatus = .complete
                    job.status = .complete
                    job.completedAt = Date()

                    let wallpaper = Wallpaper(
                        remoteImageURL: status.imageURL,
                        styleTemplateName: style.name
                    )
                    wallpaper.child = child
                    wallpaper.generationJob = job
                    context.insert(wallpaper)

                    isGenerating = false
                    await downloadWallpaper(from: status.imageURL)
                    return
                } else if status.status == "failed" {
                    generationStatus = .failed
                    job.status = .failed
                    // Prefer the server's reason. generate-wallpaper writes error_message
                    // on every failure path, and "No image in response" tells you far more
                    // than a generic apology does.
                    errorMessage = status.errorMessage ?? "Wallpaper generation failed. Please try again."
                    isGenerating = false
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }

                consecutiveFailures += 1
                if consecutiveFailures >= Self.maxConsecutivePollFailures {
                    errorMessage = error.localizedDescription
                    generationStatus = .failed
                    job.status = .failed
                    isGenerating = false
                    return
                }
            }
        }

        // Timeout
        if !Task.isCancelled {
            errorMessage = "Generation is taking longer than expected. Please check your wallpapers again shortly."
            generationStatus = .failed
            isGenerating = false
        }
    }

    /// Asks for a fresh link and downloads again. Never starts a new paid generation.
    func retryDownload() async {
        guard let finishedJobID else { return }
        downloadError = nil
        let status = try? await supabaseService.pollWallpaperStatus(jobID: finishedJobID)
        await downloadWallpaper(from: status?.imageURL)
    }

    private func downloadWallpaper(from link: String?) async {
        do {
            guard let link, let url = URL(string: link) else { throw URLError(.badURL) }
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let image = UIImage(data: data) else {
                throw URLError(.badServerResponse)
            }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent("Fridgeworthy wallpaper.\(url.pathExtension)")
            try data.write(to: file, options: .atomic)
            wallpaperFileURL = file
            wallpaperImage = image
        } catch {
            downloadError = "Your wallpaper is ready, but it couldn't be downloaded. Check your connection and try again."
        }
    }

    func cancel() {
        pollingTask?.cancel()
        pollingTask = nil
        isGenerating = false
        generationStatus = .pending
    }
}
