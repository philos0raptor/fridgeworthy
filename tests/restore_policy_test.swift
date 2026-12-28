import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum RestorePolicyTests {
    static func main() async throws {
        let a = UUID(), b = UUID(), c = UUID()

        expect(RestorePolicy.missing(cloud: [a, b, b], beforeFetch: [], now: []) == [a, b],
            "an empty phone gets everything once")
        expect(RestorePolicy.missing(cloud: [a, b], beforeFetch: [a], now: [a]) == [b],
            "records already on the phone are left alone")
        expect(RestorePolicy.missing(cloud: [a, b], beforeFetch: [a], now: []) == [b],
            "a record deleted during the fetch stays deleted")
        expect(RestorePolicy.missing(cloud: [c], beforeFetch: [], now: [c]) == [],
            "a record added during the fetch is not added twice")

        func drawing(_ id: UUID, cloud: String?, file: String, age: Double) -> RestorePolicy.Drawing {
            .init(id: id, storagePath: cloud, localImagePath: file, createdAt: Date(timeIntervalSince1970: -age))
        }
        let waiting = RestorePolicy.needingImages([
            drawing(a, cloud: "x/a.jpg", file: "", age: 20),
            drawing(b, cloud: "x/b.jpg", file: "lost.jpg", age: 10),
            drawing(c, cloud: "x/c.jpg", file: "kept.jpg", age: 1),
            drawing(UUID(), cloud: nil, file: "gone.jpg", age: 1),
        ], existingFiles: ["kept.jpg"])
        expect(waiting == [b, a], "only cloud drawings without a file wait, newest first")

        // 2,350 rows from a server that returns at most 1,000 at a time.
        let all = (0..<2350).map { _ in UUID() }
        var requests = 0
        let rows = try await RestorePolicy.allPages(id: { $0 }) { (after: UUID?) -> [UUID] in
            requests += 1
            let start = after.map { all.firstIndex(of: $0)! + 1 } ?? 0
            return Array(all[start...].prefix(1000))
        }
        expect(rows == all && requests == 4, "every page is read")

        func notice(checking: Bool = false, failed: Bool = false, ever: Bool = true, kids: Bool = true,
                    done: Int = 0, total: Int = 0, downloading: Bool = false, waiting: Int = 0) -> RestorePolicy.HomeNotice? {
            RestorePolicy.homeNotice(isChecking: checking, checkFailed: failed, hasEverChecked: ever, hasChildren: kids,
                downloaded: done, downloadTotal: total, isDownloading: downloading, waiting: waiting)
        }
        expect(notice(checking: true, kids: false) == .checking, "an empty phone says it is looking")
        expect(notice(checking: true) == nil, "an ordinary launch stays quiet")
        expect(notice(kids: false) == nil, "nothing saved leaves the usual first-child prompt")
        expect(notice(failed: true, kids: false) == .couldNotCheck, "a failed check is never shown as empty")
        expect(notice(failed: true, ever: false) == .couldNotCheck, "adding a child does not hide a check that never worked")
        expect(notice(failed: true) == nil, "an offline launch with art on the phone stays quiet")
        expect(notice(done: 12, total: 40, downloading: true, waiting: 28) == .downloading(done: 12, total: 40), "progress is shown")
        expect(notice(failed: true, waiting: 3) == .stillWaiting(3), "missing images are reported")
        print("restore policy tests passed")
    }
}
