import SwiftUI

/// Wallpapers already made for a child. Opening one never generates or charges for anything.
struct PastWallpapersView: View {
    let childID: UUID
    let childName: String

    @State private var viewModel = PastWallpapersViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if viewModel.loadFailed {
                    message(
                        icon: "wifi.exclamationmark",
                        title: "Couldn’t load past wallpapers",
                        detail: "They’re saved in your account. Check your connection and try again."
                    )
                    FWButton(title: "Try Again", icon: "arrow.clockwise") {
                        Task { await viewModel.load(childID: childID) }
                    }
                }

                // A failed refresh keeps the wallpapers that already loaded.
                if !viewModel.wallpapers.isEmpty {
                    ForEach(viewModel.wallpapers) { wallpaper in
                        NavigationLink {
                            PastWallpaperView(wallpaper: wallpaper)
                        } label: {
                            row(wallpaper)
                        }
                        .buttonStyle(.plain)
                    }
                } else if viewModel.isLoading {
                    ProgressView("Finding \(childName)’s wallpapers…")
                        .font(FW.Font.body(15))
                        .padding(.top, 60)
                } else if !viewModel.loadFailed {
                    message(
                        icon: "sparkles",
                        title: "No wallpapers yet",
                        detail: "Styled wallpapers you make for \(childName) will be kept here."
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
        .background(FWPaperBackground())
        .navigationTitle("Past wallpapers")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await viewModel.load(childID: childID) }
        .task { await viewModel.load(childID: childID) }
    }

    private func row(_ wallpaper: PastWallpaper) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(wallpaper.styleName)
                    .font(FW.Font.body(16, weight: .semibold))
                    .foregroundStyle(FW.Color.ink)
                if let collection = wallpaper.collection() {
                    Text("Art from \(collection)")
                        .font(FW.Font.caption(13))
                        .foregroundStyle(FW.Color.ink3)
                }
                Text("Made \(wallpaper.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(FW.Font.caption(13))
                    .foregroundStyle(FW.Color.ink3)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(FW.Color.ink3)
        }
        .padding(15)
        .background(FW.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func message(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 34))
                .foregroundStyle(FW.Color.primary)
            Text(title)
                .font(FW.Font.body(16, weight: .semibold))
            Text(detail)
                .font(FW.Font.caption(14))
                .foregroundStyle(FW.Color.ink3)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 40)
    }
}

private struct PastWallpaperView: View {
    let wallpaper: PastWallpaper
    @State private var download = WallpaperDownloadViewModel()

    var body: some View {
        WallpaperResultView(download: download, styleName: wallpaper.styleName)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(FW.Color.bg.ignoresSafeArea())
            .navigationTitle(wallpaper.styleName)
            .navigationBarTitleDisplayMode(.inline)
            .task { await download.open(wallpaper.id) }
    }
}
