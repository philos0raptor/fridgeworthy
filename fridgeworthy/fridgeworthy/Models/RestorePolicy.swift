import Foundation

/// The rules for bringing a family's art back from the cloud.
nonisolated enum RestorePolicy {
    struct Drawing {
        let id: UUID
        let storagePath: String?
        let localImagePath: String
        let createdAt: Date
    }

    enum HomeNotice: Equatable {
        case checking
        case couldNotCheck
        case downloading(done: Int, total: Int)
        case stillWaiting(Int)
    }

    /// Cloud records to add to the phone. A record that was on the phone when the fetch began
    /// and is gone now was deleted meanwhile, so it is not added back.
    static func missing(cloud: [UUID], beforeFetch: Set<UUID>, now: Set<UUID>) -> Set<UUID> {
        Set(cloud).subtracting(beforeFetch).subtracting(now)
    }

    /// Drawings whose image still has to be downloaded, newest first.
    static func needingImages(_ drawings: [Drawing], existingFiles: Set<String>) -> [UUID] {
        drawings
            .filter { !($0.storagePath ?? "").isEmpty && !existingFiles.contains($0.localImagePath) }
            .sorted { $0.createdAt > $1.createdAt }
            .map(\.id)
    }

    /// Reads until a page comes back empty, because the server may return fewer rows than asked.
    static func allPages<Row>(
        id: (Row) -> UUID,
        fetch: (_ after: UUID?) async throws -> [Row]
    ) async throws -> [Row] {
        var rows: [Row] = []
        while true {
            let page = try await fetch(rows.last.map(id))
            guard !page.isEmpty else { return rows }
            rows += page
        }
    }

    /// What Home says about restoring, or nil when there is nothing to say.
    static func homeNotice(
        isChecking: Bool,
        checkFailed: Bool,
        hasEverChecked: Bool,
        hasChildren: Bool,
        downloaded: Int,
        downloadTotal: Int,
        isDownloading: Bool,
        waiting: Int
    ) -> HomeNotice? {
        if isChecking { return hasChildren ? nil : .checking }
        if isDownloading, downloadTotal > 0 { return .downloading(done: downloaded, total: downloadTotal) }
        if checkFailed, !hasChildren || !hasEverChecked { return .couldNotCheck }
        return waiting > 0 ? .stillWaiting(waiting) : nil
    }
}
