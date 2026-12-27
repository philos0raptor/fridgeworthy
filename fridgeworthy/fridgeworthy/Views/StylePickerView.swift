import SwiftUI
import SwiftData

struct StylePickerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(RevenueCatService.self) private var revenueCatService
    @Query(sort: \StyleTemplate.sortOrder) private var styles: [StyleTemplate]
    @State private var selectedStyle: StyleTemplate?
    @State private var showPaywall = false
    @State private var styleSyncError: String?

    let child: Child
    let onStyleSelected: (StyleTemplate) -> Void

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    private let visibleSlugs = ["original", "watercolor-garden", "pencil-sketch", "muted-oil-paint"]

    private var visibleStyles: [StyleTemplate] {
        visibleSlugs.compactMap { slug in styles.first { $0.slug == slug } }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let style = selectedStyle {
                            selectedPreview(style)

                            VStack(alignment: .leading, spacing: 5) {
                                Text(style.name)
                                    .font(FW.Font.sectionTitle())
                                    .foregroundStyle(FW.Color.ink)
                                Text(style.styleDescription)
                                    .font(FW.Font.caption(14))
                                    .foregroundStyle(FW.Color.ink3)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if styleSyncError != nil {
                            Label("Couldn't refresh styles. Sign in or reconnect before generating.", systemImage: "exclamationmark.triangle.fill")
                                .font(FW.Font.caption(12))
                                .foregroundStyle(FW.Color.ink3)
                        }

                        Text("EXPLORE STYLES")
                            .font(FW.Font.micro(12))
                            .tracking(1)
                            .foregroundStyle(FW.Color.ink3)

                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(visibleStyles) { style in
                                styleThumbnail(style)
                            }
                        }
                    }
                    .padding(.horizontal, FW.Spacing.md)
                    .padding(.top, 18)
                    .padding(.bottom, 18)
                }

                FWButton(title: "Generate wallpaper", icon: "wand.and.stars") {
                    if let style = selectedStyle {
                        onStyleSelected(style)
                    }
                }
                .disabled(selectedStyle == nil || styleSyncError != nil)
                .padding(.horizontal, FW.Spacing.md)
                .padding(.vertical, 16)
            }
            .background(FW.Color.bg)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Cancel")
                                .font(.system(size: 17, weight: .medium))
                        }
                        .foregroundStyle(FW.Color.accent)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Choose style")
                        .font(.system(size: 17, weight: .semibold))
                }
            }
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
        .task {
            await StyleTemplateSyncService.sync(context: modelContext)
            styleSyncError = StyleTemplateSyncService.lastSyncError
            selectedStyle = visibleStyles.first
        }
        .onChange(of: visibleStyles.map(\.slug)) { _, _ in
            if selectedStyle == nil {
                selectedStyle = visibleStyles.first
            }
        }
    }

    private func previewAsset(for style: StyleTemplate) -> String? {
        switch style.slug {
        case "original": "StyleOriginal"
        case "watercolor-garden": "StyleWatercolor"
        case "pencil-sketch": "StylePencil"
        case "muted-oil-paint": "StyleOilPaint"
        default: nil
        }
    }

    private func selectedPreview(_ style: StyleTemplate) -> some View {
        VStack(spacing: 7) {
            if let asset = previewAsset(for: style) {
                Image(asset)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 205, height: 300)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .modifier(FW.Shadow.cardHero())
            }
            Text("Sample artwork · your wallpaper will use your child's art")
                .font(FW.Font.caption(11))
                .foregroundStyle(FW.Color.ink3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Style Thumbnail

    private func styleThumbnail(_ style: StyleTemplate) -> some View {
        let isSelected = selectedStyle?.id == style.id
        let isLocked = style.tier == .pro && !revenueCatService.isProUser

        return Button {
            if isLocked {
                showPaywall = true
            } else {
                withAnimation(.easeOut(duration: 0.18)) {
                    selectedStyle = style
                }
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(previewAsset(for: style) ?? "StyleOriginal")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 185)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: FW.Radius.thumbnail, style: .continuous))

                // Caption gradient
                .overlay(alignment: .bottom) {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.5)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    .clipShape(RoundedRectangle(cornerRadius: FW.Radius.thumbnail, style: .continuous))
                    .overlay(alignment: .bottom) {
                        Text(style.name)
                            .font(FW.Font.caption(13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.bottom, 6)
                    }
                }

                // PRO pill
                if isLocked {
                    Text("PRO")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(FW.Color.accent)
                        .clipShape(Capsule())
                        .padding(6)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: FW.Radius.thumbnail, style: .continuous)
                    .strokeBorder(isSelected ? FW.Color.accent : .clear, lineWidth: 2.5)
            )
            .shadow(
                color: isSelected ? FW.Color.accent.opacity(0.25) : .clear,
                radius: isSelected ? 6 : 0,
                y: isSelected ? 3 : 0
            )
        }
        .buttonStyle(.plain)
    }
}
