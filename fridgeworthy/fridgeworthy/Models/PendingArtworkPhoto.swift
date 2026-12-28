import UIKit

/// The reviewed display image and the full-resolution source travel together. Location data is
/// removed from the source before it is saved or uploaded.
struct PendingArtworkPhoto: Identifiable {
    let id = UUID()
    let preparedImage: UIImage
    let originalData: Data
}

struct ArtworkReviewItem: Identifiable {
    let id = UUID()
    let image: UIImage
    let originalData: Data
}

struct ArtworkReplacementRequest: Identifiable {
    let id = UUID()
    let artworkID: UUID
    let photo: PendingArtworkPhoto
}
