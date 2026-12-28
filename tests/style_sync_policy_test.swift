import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum StyleSyncPolicyTests {
    static func main() {
        let defaults = ["original", "watercolor-garden", "pencil-sketch", "muted-oil-paint"]
        let oldInstall = ["watercolor-garden", "geometric-mosaic", "pencil-sketch"]

        // Row-level security returns an empty list, not an error, when signed out.
        expect(!StyleSyncPolicy.isUsable(remoteCount: 0), "an empty server list is a failed sync")
        expect(StyleSyncPolicy.isUsable(remoteCount: 4), "a populated server list is usable")

        expect(StyleSyncPolicy.slugsToSeed(local: oldInstall, defaults: defaults, syncFailed: true)
            == ["original", "muted-oil-paint"], "older installs gain only the missing styles")
        expect(StyleSyncPolicy.slugsToSeed(local: [], defaults: defaults, syncFailed: true)
            == defaults, "fresh installs gain every style")
        expect(StyleSyncPolicy.slugsToSeed(local: defaults, defaults: defaults, syncFailed: true).isEmpty,
            "styles are never duplicated")
        expect(StyleSyncPolicy.slugsToSeed(local: oldInstall, defaults: defaults, syncFailed: false).isEmpty,
            "a successful sync is the only authority on which styles exist")
        print("style sync policy tests passed")
    }
}
