import AuthenticationServices
import CryptoKit
import Foundation

/// The parts of Sign in with Apple that don't need Apple's sheet.
enum AppleSignIn {
    /// A one-time code for a single attempt. Apple gets its hash and Supabase gets the
    /// original, so a captured reply can't be used again.
    static func makeNonce() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { hex($0) }
    }

    static func hash(_ nonce: String) -> String {
        hex(SHA256.hash(data: Data(nonce.utf8)))
    }

    /// What to tell the parent, or nil when they cancelled.
    static func message(for error: any Error) -> String? {
        switch error {
        case is CancellationError:
            return nil
        case let error as ASAuthorizationError:
            if error.code == .canceled { return nil }
            return "Apple couldn’t sign you in. Check you’re signed in to your Apple Account in Settings, then try again."
        case let error as URLError where error.code == .notConnectedToInternet:
            return "You’re offline. Connect to the internet, then try again."
        case is URLError:
            return "We couldn’t reach Fridgeworthy. Please try again."
        default:
            return "Sign-in didn’t work. Please try again."
        }
    }

    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
