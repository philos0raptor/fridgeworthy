import UIKit

/// Opens a finished wallpaper, so it can be shown, saved and shared as an image.
/// Its link is private and expires, so the link itself is never shared.
@MainActor
@Observable
final class WallpaperDownloadViewModel {
    private(set) var image: UIImage?
    private(set) var fileURL: URL?
    private(set) var errorMessage: String?

    private var wallpaperID: UUID?
    private let supabaseService = SupabaseService.shared

    /// Uses `link` when there is a fresh one, otherwise asks for one. Never starts a new paid
    /// generation.
    func open(_ id: UUID, link: String? = nil) async {
        if wallpaperID == id, image != nil { return }
        reset()
        wallpaperID = id
        do {
            var link = link
            if link == nil { link = try await supabaseService.pollWallpaperStatus(jobID: id).imageURL }
            guard let link, let url = URL(string: link) else { throw URLError(.badURL) }
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let image = UIImage(data: data) else {
                throw URLError(.badServerResponse)
            }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent("Fridgeworthy wallpaper.\(url.pathExtension)")
            try data.write(to: file, options: .atomic)
            fileURL = file
            self.image = image
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = "Your wallpaper is saved, but it couldn't be downloaded. Check your connection and try again."
        }
    }

    func retry() async {
        guard let wallpaperID else { return }
        await open(wallpaperID)
    }

    func reset() {
        wallpaperID = nil
        image = nil
        fileURL = nil
        errorMessage = nil
    }
}
