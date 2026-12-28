import Photos
import SwiftUI

/// A finished wallpaper with Save and Share, whether just made or reopened later.
struct WallpaperResultView: View {
    let download: WallpaperDownloadViewModel
    let styleName: String

    @State private var saveState: SaveState = .idle

    enum SaveState: Equatable {
        case idle
        case saving
        case saved
        case failed(String)
    }

    var body: some View {
        VStack(spacing: 20) {
            if let image = download.image, let fileURL = download.fileURL {
                // The frame takes the wallpaper's shape, so nothing is cropped or spills out.
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: FW.Radius.deviceScreen, style: .continuous))
                    .padding(4)
                    .background(
                        Color.black,
                        in: RoundedRectangle(cornerRadius: FW.Radius.deviceOuter, style: .continuous)
                    )
                    .frame(maxHeight: 560)
                    .modifier(FW.Shadow.cardHero())
                    .accessibilityLabel("Your \(styleName) wallpaper")

                HStack(spacing: 12) {
                    FWButton(title: saveButtonTitle, icon: saveButtonIcon) {
                        Task { await saveWallpaper(fileURL: fileURL) }
                    }
                    .disabled(saveState == .saving || saveState == .saved)

                    ShareLink(
                        item: fileURL,
                        preview: SharePreview("Fridgeworthy wallpaper", image: Image(uiImage: image))
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(FW.Color.ink)
                            .frame(width: 54, height: 54)
                            .background(FW.Color.surface2)
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, FW.Spacing.md)

                if case .failed(let message) = saveState {
                    Text(message)
                        .font(FW.Font.caption(13))
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, FW.Spacing.md)
                }

                Text("After saving, choose this image in your device’s wallpaper settings.")
                    .font(FW.Font.caption(13))
                    .foregroundStyle(FW.Color.ink3)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, FW.Spacing.md)
            } else if let downloadError = download.errorMessage {
                Text(downloadError)
                    .font(FW.Font.body())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(FW.Color.ink2)
                FWButton(title: "Try Again", icon: "arrow.clockwise") {
                    Task { await download.retry() }
                }
            } else {
                ProgressView("Opening your wallpaper…")
                    .font(FW.Font.body(15))
            }
        }
        .padding(FW.Spacing.md)
    }

    private var saveButtonTitle: String {
        switch saveState {
        case .idle, .failed: return "Save to Photos"
        case .saving: return "Saving…"
        case .saved: return "Saved"
        }
    }

    private var saveButtonIcon: String {
        switch saveState {
        case .saved: return "checkmark"
        default: return "square.and.arrow.down"
        }
    }

    private func saveWallpaper(fileURL: URL) async {
        saveState = .saving
        do {
            let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
            let granted: Bool
            switch status {
            case .authorized, .limited:
                granted = true
            case .notDetermined:
                let newStatus = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                granted = newStatus == .authorized || newStatus == .limited
            default:
                granted = false
            }
            guard granted else {
                saveState = .failed("Photo library access denied. Enable it in Settings to save wallpapers.")
                return
            }

            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: fileURL, options: nil)
            }
            saveState = .saved
        } catch {
            saveState = .failed(error.localizedDescription)
        }
    }
}
