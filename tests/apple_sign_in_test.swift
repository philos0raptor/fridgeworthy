import AuthenticationServices
import CryptoKit
import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
enum AppleSignInTests {
    static func main() {
        expect(AppleSignIn.hash("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            "the hash must be lowercase hex SHA-256, which is what Supabase compares")

        let codes = (0..<200).map { _ in AppleSignIn.makeNonce() }
        expect(Set(codes).count == codes.count, "every attempt needs its own code")
        expect(codes.allSatisfy { $0.count == 64 && $0.allSatisfy(\.isHexDigit) }, "a code is 32 random bytes in hex")

        expect(AppleSignIn.message(for: ASAuthorizationError(.canceled)) == nil, "cancelling is not an error")
        expect(AppleSignIn.message(for: CancellationError()) == nil, "a cancelled task is not an error")

        let offline = AppleSignIn.message(for: URLError(.notConnectedToInternet))
        expect(offline?.contains("offline") == true, "being offline should be named")
        let unreachable = AppleSignIn.message(for: URLError(.cannotConnectToHost))
        expect(unreachable != nil && unreachable != offline, "an unreachable server is not the parent being offline")

        let apple = AppleSignIn.message(for: ASAuthorizationError(.unknown))
        expect(apple?.contains("Settings") == true, "a phone with no Apple Account should point to Settings")

        let raw = NSError(domain: "server", code: 400, userInfo: [NSLocalizedDescriptionKey: "Provider not enabled"])
        let other = AppleSignIn.message(for: raw)
        expect(other != nil && other?.contains("Provider") == false, "server wording must not reach a parent")
        print("Apple sign-in tests passed")
    }
}
