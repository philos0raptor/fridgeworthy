/// Decides when the built-in styles stand in for the server's.
enum StyleSyncPolicy {
    /// Row-level security hides styles from signed-out callers by returning no rows rather
    /// than an error, so an empty list means the sync did not work.
    static func isUsable(remoteCount: Int) -> Bool {
        remoteCount > 0
    }

    /// Built-in styles to add locally. After a good sync the server alone decides which
    /// styles exist, because generating with one it lacks would fail.
    static func slugsToSeed(local: [String], defaults: [String], syncFailed: Bool) -> [String] {
        guard syncFailed else { return [] }
        return defaults.filter { !local.contains($0) }
    }
}
