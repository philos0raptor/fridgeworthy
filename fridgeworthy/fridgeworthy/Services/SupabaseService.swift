import Foundation
import Supabase

/// Central Supabase client wrapper. All network calls to Supabase go through this service.
final class SupabaseService {
    static let shared = SupabaseService()

    let client: SupabaseClient

    private init() {
        client = SupabaseClient(supabaseURL: AppConfig.supabaseURL, supabaseKey: AppConfig.supabaseAnonKey)
    }

    // MARK: - Account

    /// Whose sign-in is saved on this phone, even if it has expired.
    var savedAccountID: UUID? { client.auth.currentSession?.user.id }

    /// The last sign-in used to ask for a deletion. The library forgets a sign-in as soon as the
    /// server refuses to renew it, but it still works for up to an hour, long enough to confirm
    /// a deletion whose reply was lost.
    private var deletionSession: Session?

    /// Deletes the signed-in account and everything it has in the cloud. Returns only when the
    /// server confirms it. `willAsk` runs just before the request goes out.
    func deleteAccount(id: UUID, willAsk: () -> Void) async throws(AccountDeletionPolicy.Failure) {
        let saved = client.auth.currentSession ?? deletionSession
        let session: Session
        do {
            session = try await client.auth.refreshSession()
        } catch {
            guard Self.wasRefusedSignIn(error) else { throw .notSent }
            guard let saved, saved.expiresAt > Date.now.timeIntervalSince1970 else { throw .signInExpired }
            session = saved
        }
        guard session.user.id == id else { throw .signInExpired }
        deletionSession = session

        willAsk()
        do {
            let reply: DeleteAccountReply = try await client.functions.invoke(
                "delete-account",
                options: .init(headers: ["Authorization": "Bearer \(session.accessToken)"])
            )
            guard reply.deleted else { throw AccountDeletionPolicy.Failure.noAnswer }
            deletionSession = nil
        } catch let error as URLError where AccountDeletionPolicy.neverSent(error.code) {
            throw .notSent
        } catch FunctionsError.httpError(code: 401, _) {
            throw .signInExpired
        } catch {
            throw .noAnswer
        }
    }

    private static func wasRefusedSignIn(_ error: Error) -> Bool {
        switch error {
        case Auth.AuthError.sessionMissing: true
        case Auth.AuthError.api(_, _, _, let response):
            AccountDeletionPolicy.isRefusal(statusCode: response.statusCode)
        default: false
        }
    }

    /// Finished wallpapers across all the account's children.
    func countWallpapers() async throws -> Int {
        try await client.from("wallpapers")
            .select("id", head: true, count: .exact)
            .eq("status", value: "complete")
            .execute()
            .count ?? 0
    }

    // MARK: - Style Templates

    func fetchStyleTemplates() async throws -> [StyleTemplateDTO] {
        try await client.from("style_templates")
            .select()
            .order("sort_order")
            .execute()
            .value
    }

    // MARK: - Profiles

    func upsertProfile(id: UUID, email: String?, displayName: String?) async throws {
        try await client.from("profiles")
            .upsert([
                "id": id.uuidString,
                "email": email ?? "",
                "display_name": displayName ?? "",
            ])
            .execute()
    }

    // MARK: - Children

    func fetchChildren() async throws -> [ChildDTO] {
        try await client.from("children")
            .select()
            .order("created_at")
            .execute()
            .value
    }

    /// Every child and drawing the account has saved.
    ///
    /// The server answers a signed-out request with an empty list, not an error. So this only
    /// succeeds if one valid session covered every request; otherwise a lapsed session would
    /// look like a family with no art.
    func fetchFamily(accountID: UUID) async throws -> CloudFamily {
        for _ in 0..<2 {
            let session = try await client.auth.session
            guard session.user.id == accountID else { throw FamilyFetchError() }
            let children: [ChildDTO] = try await fetchAll("children", id: \.id)
            let artworks: [ArtworkDTO] = try await fetchAll("artworks", id: \.id)
            if try await client.auth.session.accessToken == session.accessToken {
                return CloudFamily(
                    children: children.filter { $0.profileID == accountID },
                    artworks: artworks
                )
            }
        }
        throw FamilyFetchError()
    }

    private func fetchAll<Row: Decodable & Sendable>(_ table: String, id: (Row) -> UUID) async throws -> [Row] {
        try await RestorePolicy.allPages(id: id) { last in
            try Task.checkCancellation()
            var query = client.from(table).select()
            if let last { query = query.gt("id", value: last.uuidString) }
            return try await query.order("id").limit(1000).execute().value
        }
    }

    func insertChild(id: UUID, name: String, profileID: UUID) async throws -> ChildDTO {
        try await client.from("children")
            .insert([
                "id": id.uuidString,
                "name": name,
                "profile_id": profileID.uuidString,
            ])
            .select()
            .single()
            .execute()
            .value
    }

    /// Creates the child or updates its name and colour.
    func saveChild(id: UUID, profileID: UUID, name: String, colorIndex: Int?, createdAt: Date) async throws {
        let row = ChildRow(
            id: id,
            profileID: profileID,
            name: name,
            colorIndex: colorIndex,
            createdAt: ISO8601DateFormatter().string(from: createdAt)
        )
        try await client.from("children")
            .upsert(row, returning: .minimal)
            .execute()
    }

    /// Deletes a child with all their drawings and wallpapers. Throws if the child is still
    /// there; returns false if the child is gone but some drawing files are not.
    func deleteChild(id: UUID) async throws -> Bool {
        // Without a session the delete below would match nothing and still look successful.
        let profileID = try await client.auth.session.user.id

        // Access to wallpaper files is checked through the child's row, so they go first.
        try await removeFolder(id.uuidString.lowercased(), bucket: "wallpapers")
        try await client.from("children")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()

        // Older versions stored artwork under uppercase folder names.
        let folder = "\(profileID.uuidString)/\(id.uuidString)"
        do {
            try await removeFolder(folder.lowercased(), bucket: "artworks")
            try await removeFolder(folder, bucket: "artworks")
            return true
        } catch {
            return false
        }
    }

    private func removeFolder(_ folder: String, bucket: String) async throws {
        let files = client.storage.from(bucket)
        while true {
            let found = try await files.list(path: folder, options: SearchOptions(limit: 100))
            guard !found.isEmpty else { return }
            let removed = try await files.remove(paths: found.map { "\(folder)/\($0.name)" })
            // Storage skips files it won't let us delete instead of reporting an error.
            guard !removed.isEmpty else { throw FileRemovalError() }
        }
    }

    /// A child may have been saved locally while its first cloud insert failed.
    /// Confirm the signed-in account owns it before uploading an artwork row.
    func ensureChildExists(id: UUID, name: String) async throws {
        let profileID = try await client.auth.session.user.id
        let existing: [ChildDTO] = try await client.from("children")
            .select()
            .eq("id", value: id.uuidString)
            .execute()
            .value
        if !existing.isEmpty { return }

        do {
            _ = try await insertChild(id: id, name: name, profileID: profileID)
        } catch {
            // Another in-flight child insert may have won the race.
            let raced: [ChildDTO] = try await client.from("children")
                .select()
                .eq("id", value: id.uuidString)
                .execute()
                .value
            if raced.isEmpty { throw error }
        }
    }

    // MARK: - Artworks

    /// How long a minted artwork URL stays valid. Long enough to outlive any screen
    /// that renders it, short enough that a leaked URL stops working the same day.
    private static let artworkURLLifetime = 60 * 60 * 8

    /// Uploads artwork and returns its **storage path** — not a URL.
    ///
    /// The path is `{profileID}/{childID}/{uuid}.{extension}`. That leading profile segment is
    /// what the storage policy checks (see `002_scope_artwork_storage.sql`), so uploading
    /// outside your own prefix is rejected by Postgres rather than trusted from the client.
    func uploadArtwork(imageData: Data, childID: UUID, contentType: String = "image/jpeg", fileExtension: String = "jpg") async throws -> String {
        let profileID = try await client.auth.session.user.id
        let path = "\(profileID.uuidString.lowercased())/\(childID.uuidString.lowercased())/\(UUID().uuidString.lowercased()).\(fileExtension)"

        try await client.storage.from("artworks")
            .upload(path, data: imageData, options: .init(contentType: contentType))

        return path
    }

    /// Mints a short-lived signed URL for a stored artwork path.
    ///
    /// The bucket is private, so this is the only way to render one. Signed URLs expire,
    /// which is why the path — not the URL — is what gets persisted.
    func signedArtworkURL(path: String) async throws -> String {
        let url = try await client.storage.from("artworks")
            .createSignedURL(path: path, expiresIn: Self.artworkURLLifetime)
        return url.absoluteString
    }

    func downloadArtwork(path: String) async throws -> Data {
        try await client.storage.from("artworks").download(path: path)
    }

    func insertArtwork(
        id: UUID,
        childID: UUID,
        storagePath: String,
        originalStoragePath: String? = nil,
        title: String? = nil,
        createdAt: Date = Date()
    ) async throws -> ArtworkDTO {
        var values = [
            "id": id.uuidString,
            "child_id": childID.uuidString,
            "image_url": storagePath,
            "title": title ?? "",
            "created_at": ISO8601DateFormatter().string(from: createdAt),
        ]
        if let originalStoragePath {
            values["original_image_url"] = originalStoragePath
        }
        return try await client.from("artworks")
            .insert(values)
            .select()
            .single()
            .execute()
            .value
    }

    /// Returns false when the signed-in account has no such drawing in the cloud, which the
    /// server does not report as an error.
    func updateArtworkTitle(id: UUID, title: String?) async throws -> Bool {
        struct Updated: Decodable { let id: UUID }
        let rows: [Updated] = try await client.from("artworks")
            .update(["title": title ?? ""])
            .eq("id", value: id.uuidString)
            .select("id")
            .execute()
            .value
        return !rows.isEmpty
    }

    func fetchArtworks(childID: UUID) async throws -> [ArtworkDTO] {
        try await client.from("artworks")
            .select()
            .eq("child_id", value: childID.uuidString)
            .order("created_at", ascending: false)
            .execute()
            .value
    }

    func deleteArtwork(id: UUID) async throws {
        try await client.from("artworks")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    /// Returns false when the signed-in account has no such drawing in the cloud.
    func updateArtworkImages(id: UUID, preparedPath: String, originalPath: String) async throws -> Bool {
        struct Updated: Decodable { let id: UUID }
        let rows: [Updated] = try await client.from("artworks")
            .update([
                "image_url": preparedPath,
                "original_image_url": originalPath,
                "description": "",
            ])
            .eq("id", value: id.uuidString)
            .select("id")
            .execute()
            .value
        return !rows.isEmpty
    }

    /// True when the database answered with a refusal, so nothing was saved. Other failures,
    /// such as a lost connection, leave that unknown.
    static func wasRefused(_ error: Error) -> Bool { error is PostgrestError }

    func removeArtworkFiles(paths: [String]) async throws {
        guard !paths.isEmpty else { return }
        _ = try await client.storage.from("artworks").remove(paths: paths)
    }

    // MARK: - Wallpaper Generation

    /// Starts a wallpaper generation job.
    ///
    /// Identifies the style by **slug**, not id. A locally-seeded template carries a
    /// client-generated UUID the server has never seen, so sending an id 404s every time
    /// (see `003_style_template_slugs.sql`).
    func generateWallpaper(childID: UUID, styleSlug: String, period: ArtworkPeriod? = nil) async throws -> UUID {
        var body = [
            "child_id": childID.uuidString,
            "style_slug": styleSlug,
        ]
        if let period {
            let formatter = ISO8601DateFormatter()
            body["period_start"] = formatter.string(from: period.start)
            body["period_end"] = formatter.string(from: period.end)
        }
        let response: GenerateWallpaperResponse = try await client.functions.invoke(
            "generate-wallpaper",
            options: .init(body: body)
        )
        return response.wallpaperID
    }

    /// The child's finished wallpapers, newest first.
    func fetchPastWallpapers(childID: UUID) async throws -> [PastWallpaper] {
        // Without a session the server answers with an empty list, which would look like
        // every wallpaper is gone.
        _ = try await client.auth.session
        let rows: [PastWallpaperDTO] = try await client.from("wallpapers")
            .select("id, created_at, period_start, period_end, style_templates(name)")
            .eq("child_id", value: childID.uuidString)
            .eq("status", value: "complete")
            .order("created_at", ascending: false)
            .execute()
            .value
        return rows.map { row in
            PastWallpaper(
                id: row.id,
                styleName: row.style?.name ?? "Wallpaper",
                createdAt: ArtworkTimestamp.parse(row.createdAt) ?? .distantPast,
                periodStart: row.periodStart.flatMap(ArtworkTimestamp.parse),
                periodEnd: row.periodEnd.flatMap(ArtworkTimestamp.parse)
            )
        }
    }

    /// Asks the server to resolve an in-flight generation, returning the current status.
    ///
    /// The server runs image editing in the background. This function returns the
    /// authenticated row status, which settles even if the app leaves the screen.
    func pollWallpaperStatus(jobID: UUID) async throws -> WallpaperStatusDTO {
        try await client.functions.invoke(
            "check-wallpaper",
            options: .init(body: ["wallpaper_id": jobID.uuidString])
        )
    }
}

private nonisolated struct DeleteAccountReply: Decodable { let deleted: Bool }
private struct FileRemovalError: Error {}
private struct FamilyFetchError: Error {}

nonisolated struct CloudFamily: Sendable {
    let children: [ChildDTO]
    let artworks: [ArtworkDTO]
}

// MARK: - DTOs

/// A missing colour is left out of the request, so it never clears one saved earlier.
nonisolated struct ChildRow: Encodable, Sendable {
    let id: UUID
    let profileID: UUID
    let name: String
    let colorIndex: Int?
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, name
        case profileID = "profile_id"
        case colorIndex = "color_index"
        case createdAt = "created_at"
    }
}

struct StyleTemplateDTO: Codable, Identifiable, Sendable {
    let id: UUID
    let slug: String
    let name: String
    let description: String
    let previewImageURL: String?
    let promptTemplate: String
    let negativePrompt: String
    let tier: String
    let sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case id, slug, name, description
        case previewImageURL = "preview_image_url"
        case promptTemplate = "prompt_template"
        case negativePrompt = "negative_prompt"
        case tier
        case sortOrder = "sort_order"
    }
}

nonisolated struct ChildDTO: Codable, Identifiable, Sendable {
    let id: UUID
    let profileID: UUID
    let name: String
    let avatarEmoji: String
    /// Absent until migration 010 is applied.
    let colorIndex: Int?
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, name
        case profileID = "profile_id"
        case avatarEmoji = "avatar_emoji"
        case colorIndex = "color_index"
        case createdAt = "created_at"
    }
}

nonisolated struct ArtworkDTO: Codable, Identifiable, Sendable {
    let id: UUID
    let childID: UUID
    /// Storage object path, not a URL — `image_url` keeps its column name for
    /// compatibility, but holds a path. Sign it with `signedArtworkURL(path:)` to render.
    let storagePath: String
    let originalStoragePath: String?
    let title: String?
    let description: String?
    let createdAt: String

    var parsedCreatedAt: Date? {
        ArtworkTimestamp.parse(createdAt)
    }

    enum CodingKeys: String, CodingKey {
        case id, title, description
        case childID = "child_id"
        case storagePath = "image_url"
        case originalStoragePath = "original_image_url"
        case createdAt = "created_at"
    }
}

nonisolated struct PastWallpaperDTO: Decodable, Sendable {
    struct Style: Decodable, Sendable { let name: String }

    let id: UUID
    let createdAt: String
    let periodStart: String?
    let periodEnd: String?
    let style: Style?

    enum CodingKeys: String, CodingKey {
        case id
        case createdAt = "created_at"
        case periodStart = "period_start"
        case periodEnd = "period_end"
        case style = "style_templates"
    }
}

struct WallpaperStatusDTO: Codable, Sendable {
    let id: UUID
    let status: String
    let imageURL: String?
    /// Written by `generate-wallpaper` when a job fails. Previously never read, which is
    /// why a failure surfaced as a generic message instead of the actual cause.
    let errorMessage: String?

    enum CodingKeys: String, CodingKey {
        case id, status
        case imageURL = "image_url"
        case errorMessage = "error_message"
    }
}

struct GenerateWallpaperResponse: Codable, Sendable {
    let wallpaperID: UUID
    let status: String
    let imageURL: String?

    enum CodingKeys: String, CodingKey {
        case wallpaperID = "wallpaper_id"
        case status
        case imageURL = "image_url"
    }
}
