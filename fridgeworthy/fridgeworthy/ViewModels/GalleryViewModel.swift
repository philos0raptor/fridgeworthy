import Foundation
import SwiftData

@MainActor
@Observable
final class GalleryViewModel {
    var artworks: [Artwork] = []
    var isLoading = false
    var errorMessage: String?

    private let supabaseService = SupabaseService.shared

    func loadArtworks(for child: Child) {
        artworks = child.artworks.sorted { $0.createdAt > $1.createdAt }
    }

    func deleteArtwork(_ artwork: Artwork, context: ModelContext) async {
        // Remove from remote
        do {
            try await supabaseService.deleteArtwork(id: artwork.id)
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        // Remove locally
        context.delete(artwork)
        artworks.removeAll { $0.id == artwork.id }
    }
}
