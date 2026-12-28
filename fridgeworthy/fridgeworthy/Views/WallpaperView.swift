import SwiftUI
import SwiftData

struct WallpaperView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthService.self) private var authService
    @State private var viewModel = WallpaperGenerationViewModel()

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
                WallpaperResultView(download: viewModel.download, styleName: style.name)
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
