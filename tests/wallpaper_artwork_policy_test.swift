import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum WallpaperArtworkPolicyTests {
    static func main() {
        typealias Policy = WallpaperArtworkPolicy
        expect(Policy.summary(count: 1, childName: "Kaia") == "Using 1 artwork from Kaia", "singular")
        expect(Policy.summary(count: 2, childName: "Kaia") == "Using 2 artworks from Kaia", "plural")
        expect(Policy.summary(count: 16, childName: "Kaia") == "Using 16 artworks from Kaia", "at the limit")
        expect(Policy.summary(count: 24, childName: "Kaia") == "Using 16 of 24 artworks from Kaia",
            "collections over the server limit say so")

        expect(Policy.uploadFailureMessage(remaining: 0) == nil, "nothing left means generation can start")
        expect(Policy.uploadFailureMessage(remaining: 1)?.contains("1 drawing ") == true, "names one missing drawing")
        expect(Policy.uploadFailureMessage(remaining: 3)?.contains("3 drawings ") == true, "names several missing drawings")
        print("wallpaper artwork policy tests passed")
    }
}
