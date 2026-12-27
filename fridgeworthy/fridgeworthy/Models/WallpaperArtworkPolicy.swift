import Foundation

/// What the app tells a parent about the drawings going into a wallpaper.
enum WallpaperArtworkPolicy {
    /// Mirrors the limit passed to `chooseArtwork` in the generate-wallpaper function.
    static let maxArtworks = 16

    static func summary(count: Int, childName: String) -> String {
        if count > maxArtworks {
            return "Using \(maxArtworks) of \(count) artworks from \(childName)"
        }
        return "Using \(count) artwork\(count == 1 ? "" : "s") from \(childName)"
    }

    /// Nil when every drawing reached the server and generation can start.
    static func uploadFailureMessage(remaining: Int) -> String? {
        guard remaining > 0 else { return nil }
        let drawings = remaining == 1 ? "1 drawing" : "\(remaining) drawings"
        return "\(drawings) couldn't be uploaded, so the wallpaper would be incomplete. Check your connection and try again."
    }
}
