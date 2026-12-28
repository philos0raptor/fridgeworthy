import Foundation

@MainActor
@Observable
final class PastWallpapersViewModel {
    private(set) var wallpapers: [PastWallpaper] = []
    private(set) var isLoading = true
    private(set) var loadFailed = false

    private let supabaseService = SupabaseService.shared

    func load(childID: UUID) async {
        isLoading = true
        loadFailed = false
        do {
            wallpapers = try await supabaseService.fetchPastWallpapers(childID: childID)
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
        }
        isLoading = false
    }
}
