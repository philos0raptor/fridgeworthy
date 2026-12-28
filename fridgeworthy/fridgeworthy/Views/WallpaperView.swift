import SwiftUI
import SwiftData
import Photos

struct WallpaperView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthService.self) private var authService
    @State private var viewModel = WallpaperGenerationViewModel()
    @State private var saveState: SaveState = .idle

    enum SaveState: Equatable {
        case idle
        case saving
        case saved
        case failed(String)
    }

    let child: Child
    let style: StyleTemplate
    var period: ArtworkPeriod? = nil

    private var artworkCount: Int {
        child.artworks.filter { period?.contains($0.createdAt) ?? true }.count
    }

    private var periodLabel: String? {
        guard let period else { return nil }
        if period.kind == .month {
            return period.start.formatted(.dateTime.month(.wide).year())
        }
        let lastDay = period.end.addingTimeInterval(-1)
        return "\(period.start.formatted(.dateTime.month(.abbreviated).day())) – \(lastDay.formatted(.dateTime.month(.abbreviated).day()))"
    }

    var body: some View {
        VStack {
            switch viewModel.generationStatus {
            case .pending:
                readyToGenerate
            case .processing:
                generatingView
            case .complete:
                wallpaperPreview
            case .failed:
                failedView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FW.Color.bg.ignoresSafeArea())
        .navigationTitle("Wallpaper")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var readyToGenerate: some View {
        VStack(spacing: 24) {
            Spacer()

            // Device frame preview
            RoundedRectangle(cornerRadius: FW.Radius.deviceOuter, style: .continuous)
                .fill(Color.black)
                .frame(width: 200, height: 340)
                .overlay {
                    RoundedRectangle(cornerRadius: FW.Radius.deviceScreen, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [FW.Color.cream1, FW.Color.accent.opacity(0.15)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .padding(4)
                        .overlay {
                            VStack(spacing: 4) {
                                Image(systemName: "wand.and.stars")
                                    .font(.system(size: 32))
                                    .foregroundStyle(FW.Color.accent.opacity(0.5))
                                Text(style.name)
                                    .font(FW.Font.caption(13, weight: .medium))
                                    .foregroundStyle(FW.Color.ink3)
                            }
                        }
                }
                .modifier(FW.Shadow.cardHero())

            Text("Ready to create your \(style.name) wallpaper")
                .font(FW.Font.sectionTitle())
                .multilineTextAlignment(.center)

            Text(WallpaperArtworkPolicy.summary(count: artworkCount, childName: child.name))
                .font(FW.Font.body(15))
                .foregroundStyle(FW.Color.ink3)

            if let periodLabel {
                Text(periodLabel)
                    .font(FW.Font.caption(13))
                    .foregroundStyle(FW.Color.ink3)
            }

            FWButton(title: "Generate Wallpaper", icon: "wand.and.stars") {
                Task {
                    viewModel.generate(for: child, style: style, period: period, authService: authService, context: modelContext)
                }
            }
            .padding(.horizontal, FW.Spacing.xl)

            Text("Selected artwork is sent to OpenAI to create this wallpaper.")
                .font(FW.Font.caption(12))
                .foregroundStyle(FW.Color.ink3)
                .multilineTextAlignment(.center)
                .padding(.horizontal, FW.Spacing.xl)

            Spacer()
        }
        .padding(.horizontal, FW.Spacing.md)
    }

    private var generatingView: some View {
        VStack(spacing: 24) {
            Spacer()

            ProgressView()
                .scaleEffect(2)
                .tint(FW.Color.accent)

            Text("Creating your wallpaper...")
                .font(FW.Font.sectionTitle())

            Text("This may take a few minutes")
                .font(FW.Font.body(15))
                .foregroundStyle(FW.Color.ink3)

            Spacer()
        }
    }

    private var wallpaperPreview: some View {
        VStack(spacing: 20) {
            if let image = viewModel.wallpaperImage, let fileURL = viewModel.wallpaperFileURL {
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
                    .accessibilityLabel("Your \(style.name) wallpaper")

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
            } else if let downloadError = viewModel.downloadError {
                Text(downloadError)
                    .font(FW.Font.body())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(FW.Color.ink2)
                FWButton(title: "Try Again", icon: "arrow.clockwise") {
                    Task { await viewModel.retryDownload() }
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

    private var failedView: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.orange)

            Text(viewModel.errorMessage ?? "Something went wrong")
                .font(FW.Font.body())
                .multilineTextAlignment(.center)
                .foregroundStyle(FW.Color.ink2)

            if authService.currentUserID == nil {
                FWButton(title: "Sign In", icon: "person.crop.circle") {
                    Task { await authService.signOut() }
                }
                .padding(.horizontal, FW.Spacing.xl)
            } else {
                FWButton(title: "Try Again", icon: "arrow.clockwise") {
                    Task {
                        viewModel.generate(for: child, style: style, period: period, authService: authService, context: modelContext)
                    }
                }
                .padding(.horizontal, FW.Spacing.xl)
            }

            Spacer()
        }
        .padding(.horizontal, FW.Spacing.md)
    }
}
