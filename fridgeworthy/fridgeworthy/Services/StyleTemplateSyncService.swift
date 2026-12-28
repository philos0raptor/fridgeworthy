import Foundation
import SwiftData

@MainActor
enum StyleTemplateSyncService {

    /// Set when the last `sync` could not reach the server. The local seed still runs, so
    /// the picker works — but the seeded rows carry client-generated IDs the server has
    /// never seen, and generation will 404 on them. Callers should surface this rather
    /// than let a styled-but-unusable picker look healthy.
    private(set) static var lastSyncError: String?

    private enum SyncError: LocalizedError {
        case noStylesReturned
        var errorDescription: String? { "The server returned no styles. Sign in to refresh them." }
    }

    static func sync(context: ModelContext) async {
        lastSyncError = nil

        do {
            let remoteDTOs = try await SupabaseService.shared.fetchStyleTemplates()

            guard StyleSyncPolicy.isUsable(remoteCount: remoteDTOs.count) else {
                throw SyncError.noStylesReturned
            }

            let local = try context.fetch(FetchDescriptor<StyleTemplate>())

            for dto in remoteDTOs {
                // Match on slug, never id — the two sides generate ids independently.
                // Fall back to name so rows seeded before slugs existed get adopted and
                // updated in place rather than duplicated alongside their server twin.
                let existing = local.first { $0.slug == dto.slug }
                    ?? local.first { $0.slug.isEmpty && $0.name == dto.name }

                if let existing {
                    existing.slug = dto.slug
                    existing.name = dto.name
                    existing.styleDescription = dto.description
                    existing.previewImageURL = dto.previewImageURL
                    existing.promptTemplate = dto.promptTemplate
                    existing.negativePrompt = dto.negativePrompt
                    existing.tier = SubscriptionTier(rawValue: dto.tier) ?? .free
                    existing.sortOrder = dto.sortOrder
                } else {
                    let template = StyleTemplate(
                        id: dto.id,
                        slug: dto.slug,
                        name: dto.name,
                        styleDescription: dto.description,
                        previewImageURL: dto.previewImageURL,
                        promptTemplate: dto.promptTemplate,
                        negativePrompt: dto.negativePrompt,
                        tier: SubscriptionTier(rawValue: dto.tier) ?? .free,
                        sortOrder: dto.sortOrder
                    )
                    context.insert(template)
                }
            }
        } catch {
            // Fall through to the local seed so the picker is still usable offline — but
            // record why, because the seeded templates cannot generate. Discarding this
            // error is what let a broken sync masquerade as a working style picker.
            lastSyncError = error.localizedDescription
        }

        seedMissingDefaults(context: context, syncFailed: lastSyncError != nil)
    }

    /// Inserts any built-in style the local store lacks, so older installs gain new styles too.
    /// Matches the active styles in supabase/migrations/008_wallpaper_style_choices.sql so
    /// the picker is usable in dev without a live Supabase backend.
    private static func seedMissingDefaults(context: ModelContext, syncFailed: Bool) {
        let descriptor = FetchDescriptor<StyleTemplate>()
        let existing = (try? context.fetch(descriptor)) ?? []
        let missing = StyleSyncPolicy.slugsToSeed(
            local: existing.map(\.slug),
            defaults: Self.defaults.map(\.slug),
            syncFailed: syncFailed
        )
        guard !missing.isEmpty else { return }

        for defaults in Self.defaults where missing.contains(defaults.slug) {
            context.insert(StyleTemplate(
                slug: defaults.slug,
                name: defaults.name,
                styleDescription: defaults.description,
                promptTemplate: defaults.promptTemplate,
                tier: defaults.tier,
                sortOrder: defaults.sortOrder
            ))
        }
        try? context.save()
    }

    private struct StyleDefaults {
        /// Must match the backfill in 003_style_template_slugs.sql exactly. If these
        /// drift, an offline-seeded style resolves to nothing server-side and generation
        /// 404s — the original #11 bug, reintroduced quietly.
        let slug: String
        let name: String
        let description: String
        let promptTemplate: String
        let tier: SubscriptionTier
        let sortOrder: Int
    }

    private static let defaults: [StyleDefaults] = [
        StyleDefaults(
            slug: "original",
            name: "Original",
            description: "One composition from all the artwork, keeping the child's marks and colors",
            promptTemplate: "Combine the artwork into one cohesive portrait composition without applying a new art style.",
            tier: .free,
            sortOrder: 0
        ),
        StyleDefaults(
            slug: "watercolor-garden",
            name: "Watercolor",
            description: "Soft color washes around the child's original shapes and lines",
            promptTemplate: "A seamless phone wallpaper in soft watercolor storybook style, cold-press paper texture, gentle color bleeds. Blend the children's artwork motifs — {artwork_description} — in a whimsical garden scene with flowers, leaves, and soft sunlight. Use colors from this palette: {color_palette}. Pastel palette, no harsh edges. {aspect_ratio} {resolution}",
            tier: .free,
            sortOrder: 1
        ),
        StyleDefaults(
            slug: "pencil-sketch",
            name: "Pencil Sketch",
            description: "Graphite lines and gentle shading on warm paper",
            promptTemplate: "A seamless phone wallpaper in detailed pencil sketch style on warm cream paper. Render the children's artwork subjects — {artwork_description} — as refined graphite pencil drawings with visible cross-hatching and soft shading. Scattered across the composition with generous white space. {aspect_ratio} {resolution}",
            tier: .free,
            sortOrder: 2
        ),
        StyleDefaults(
            slug: "muted-oil-paint",
            name: "Muted Oil Paint",
            description: "Soft brushwork in muted blues, dusty pinks, ochre, sage, and terracotta",
            promptTemplate: "Combine the artwork into one cohesive portrait oil painting with expressive brushwork and a muted palette of blues, dusty pinks, ochre, sage, and terracotta.",
            tier: .free,
            sortOrder: 3
        ),
    ]
}
