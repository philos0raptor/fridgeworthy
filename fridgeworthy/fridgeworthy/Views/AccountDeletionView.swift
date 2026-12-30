import SwiftUI

/// The full-screen "Delete account" flow. The parent holds a button while the drawings leave the
/// fridge one by one; letting go puts them all back.
struct AccountDeletionView: View {
    /// Where the sign-in screen draws its fridge, so this one can shrink into it.
    let signInFridge: CGRect

    @Environment(AccountDeletionViewModel.self) private var viewModel
    @Environment(AuthService.self) private var authService
    @Environment(RestoreViewModel.self) private var restoreViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The app's fonts don't follow the phone's text size, so this screen scales them itself.
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @ScaledMetric(relativeTo: .title) private var titleScale: CGFloat = 1

    @State private var removed = 0
    @State private var holdProgress: CGFloat = 0
    @State private var holdTask: Task<Void, Never>?
    @State private var showConfirmation = false
    @State private var hasLeft = false
    @GestureState private var isPressing = false

    private static let holdSeconds = 3.2
    private static let removeSeconds = 2.0

    private var stage: AccountDeletionViewModel.Stage { viewModel.stage ?? .done }
    private var isWorking: Bool { stage == .deleting || stage == .removing }

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top + 4
            let available = proxy.size.height + proxy.safeAreaInsets.bottom
            let fridgeHeight = min(306, available * (dynamicTypeSize.isAccessibilitySize ? 0.2 : 0.34))

            ZStack(alignment: .top) {
                background(in: proxy)
                    .opacity(hasLeft ? 0 : 1)

                content
                    .padding(.top, fridgeHeight + 14)
                    .frame(maxWidth: 460)

                fridge(height: fridgeHeight, top: top, in: proxy)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.3) : .timingCurve(0.4, 0, 0.15, 1, duration: 0.9), value: stage)
        .foregroundStyle(FW.Color.ink)
        .accessibilityAddTraits(.isModal)
        .alert("Delete everything?", isPresented: $showConfirmation) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("We can't undo this or bring anything back.")
        }
        .onChange(of: stage, initial: true) { _, stage in stageChanged(to: stage) }
        .onChange(of: isPressing) { _, isPressing in isPressing ? startHold() : releaseHold() }
        .onDisappear { holdTask?.cancel() }
    }

    // MARK: - Fridge and background

    private func fridge(height: CGFloat, top: CGFloat, in proxy: GeometryProxy) -> some View {
        let origin = proxy.frame(in: .global).origin
        let restingY = height / 2
        // With Reduce Motion on, the fridge stays put and fades out instead of travelling.
        let isShrinking = hasLeft && signInFridge.height > 0 && !reduceMotion
        let offsetY: CGFloat = if isShrinking {
            signInFridge.midY - origin.y - restingY
        } else if isWorking && !reduceMotion {
            proxy.size.height * 0.4 - restingY
        } else {
            0
        }
        return FridgeWithDrawings(height: height, removed: removed, isFaint: stage == .notConfirmed)
            .scaleEffect(isShrinking ? signInFridge.height / height : 1)
            .offset(y: offsetY)
            .opacity(hasLeft && reduceMotion ? 0 : 1)
    }

    private func background(in proxy: GeometryProxy) -> some View {
        let isCovered = isWorking || stage == .done
        return FWPaperBackground(topTint: FW.Color.lavender)
            .overlay {
                RadialGradient(
                    colors: [FW.Color.paper, FW.Color.lavender],
                    center: .init(x: 0.5, y: 0.42), startRadius: 0, endRadius: proxy.size.height * 0.6
                )
                .mask {
                    Circle()
                        .frame(width: proxy.size.height * 2.6, height: proxy.size.height * 2.6)
                        .scaleEffect(isCovered || reduceMotion ? 1 : 0)
                        .position(x: proxy.size.width / 2, y: proxy.size.height * 0.88)
                }
                .opacity(isCovered || !reduceMotion ? 1 : 0)
                .ignoresSafeArea()
            }
            // The paper gradient is slightly see-through, and the calendar is behind it.
            .background(FW.Color.paper.ignoresSafeArea())
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        Group {
            switch stage {
            case .warning: warning
            case .noConnection:
                problem("Couldn't reach the server.", "Nothing was deleted.", closeTitle: "Keep my account")
            case .notConfirmed:
                problem(
                    "We couldn't confirm your account was deleted.",
                    "Some items may already be gone. Please try again.",
                    closeTitle: "Close"
                )
            case .signInExpired: signInExpired
            case .deleting: working("Deleting…")
            case .removing: working("Removing from this phone…")
            case .done: Color.clear
            }
        }
        .transition(.opacity.animation(.easeInOut(duration: 0.35)))
    }

    private var warning: some View {
        page {
            title("Delete your account?")
            Text("This permanently deletes:")
                .font(FW.Font.body(20 * titleScale))
                .foregroundStyle(FW.Color.onboardingInk)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 5) {
                ForEach(viewModel.contents?.lines ?? [], id: \.text) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 11) {
                        Image(systemName: symbol(for: line.kind))
                            .font(.system(size: 15 * textScale))
                            .foregroundStyle(FW.Color.onboardingInk)
                            .frame(width: 22 * textScale)
                            .accessibilityHidden(true)
                        Text(line.text)
                    }
                }
            }
            .font(FW.Font.body(16 * textScale))
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 7) {
                slip(viewModel.contents?.phoneOnlyWarning)
                Text("Wallpapers you saved to Photos will stay there.")
                Text("On other phones, delete the app to remove its copy.")
                Text("We can't undo this or bring anything back.")
                    .fontWeight(.semibold)
            }
            .font(FW.Font.body(15 * textScale))
            .padding(.top, 14)
        } buttons: {
            holdButton
            button("Keep my account", action: viewModel.close)
        }
    }

    private var signInExpired: some View {
        page {
            title("We can't tell if your account was deleted.")
            Text("Your sign-in has expired, so we can't check."
                + (viewModel.hasPhoneCopy ? " Your drawings are still on this phone." : ""))
                .font(FW.Font.body(16 * textScale))
                .padding(.top, 10)

            VStack(alignment: .leading, spacing: 10) {
                slip(viewModel.contents?.phoneOnlyRemovalWarning)
                Text("Afterward, sign in again to check. If anything comes back, your account wasn't deleted, and you can delete it in Settings.")
            }
            .font(FW.Font.body(15 * textScale))
            .padding(.top, 14)
        } buttons: {
            button("Remove this phone's copy", isDestructive: true) {
                Task {
                    await viewModel.removeCopy(
                        authService: authService,
                        restoreViewModel: restoreViewModel,
                        minimumTime: .seconds(Self.removeSeconds + 1.1)
                    )
                }
            }
            button("Not now", action: viewModel.close)
        }
    }

    private func problem(_ heading: String, _ detail: String, closeTitle: String) -> some View {
        page {
            title(heading)
                .padding(.top, 12)
            Text(detail)
                .font(FW.Font.body(16 * textScale))
                .padding(.top, 10)
        } buttons: {
            button("Try again", isDestructive: true, action: delete)
            button(closeTitle, action: viewModel.close)
        }
    }

    private func working(_ message: String) -> some View {
        GeometryReader { proxy in
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                    .tint(FW.Color.onboardingInk)
                Text(message)
                    .font(FW.Font.body(20 * titleScale))
                    .foregroundStyle(FW.Color.onboardingInk)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, proxy.size.height * 0.5)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Pieces

    private func page<Body: View, Buttons: View>(
        @ViewBuilder _ body: () -> Body,
        @ViewBuilder buttons: () -> Buttons
    ) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0, content: body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)

            VStack(spacing: 8, content: buttons)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(FW.Font.heroDisplay(26 * titleScale, weight: .semibold))
            .foregroundStyle(FW.Color.onboardingInk)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func slip(_ text: String?) -> some View {
        if let text {
            Text(text)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FW.Color.slip, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(FW.Color.border, lineWidth: 1)
                }
        }
    }

    private func symbol(for kind: AccountContents.Kind) -> String {
        switch kind {
        case .children: "person"
        case .drawings: "pencil"
        case .wallpapers: "iphone"
        case .signIn: "key"
        }
    }

    private func button(_ title: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            buttonLabel(title)
                .foregroundStyle(isDestructive ? FW.Color.destructive : FW.Color.onboardingInk)
                .background(isDestructive ? FW.Color.destructiveFill : FW.Color.card, in: buttonShape)
                .overlay {
                    buttonShape.strokeBorder(isDestructive ? FW.Color.destructiveBorder : FW.Color.border, lineWidth: 1)
                }
                .contentShape(buttonShape)
        }
        .buttonStyle(.plain)
    }

    private var buttonShape: RoundedRectangle { RoundedRectangle(cornerRadius: 30, style: .continuous) }

    private func buttonLabel(_ title: String) -> some View {
        Text(title)
            .font(FW.Font.body(16 * textScale, weight: .medium))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
    }

    // MARK: - Holding

    private var holdButton: some View {
        let label = buttonLabel("Hold to delete account").frame(minHeight: 58)
        return label
            .foregroundStyle(FW.Color.destructive)
            .background(FW.Color.destructiveFill)
            .overlay {
                // The same label in reverse, uncovered from the left as the hold goes on.
                label
                    .foregroundStyle(FW.Color.paper)
                    .frame(maxHeight: .infinity)
                    .background(FW.Color.destructive)
                    .mask(alignment: .leading) {
                        Rectangle().scaleEffect(x: holdProgress, anchor: .leading)
                    }
            }
            .clipShape(buttonShape)
            .overlay { buttonShape.strokeBorder(FW.Color.destructiveBorder, lineWidth: 1) }
            .contentShape(buttonShape)
            .gesture(DragGesture(minimumDistance: 0).updating($isPressing) { _, isPressing, _ in isPressing = true })
            // VoiceOver, Switch Control and Voice Control can't easily hold, so they get a tap
            // and a question instead.
            .accessibilityElement()
            .accessibilityLabel("Delete account")
            .accessibilityInputLabels(["Hold to delete account", "Delete account"])
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { showConfirmation = true }
    }

    private func startHold() {
        guard stage == .warning, holdTask == nil else { return }
        withAnimation(.linear(duration: Self.holdSeconds)) { holdProgress = 1 }
        holdTask = Task {
            await takeDrawingsDown(over: Self.holdSeconds)
            guard !Task.isCancelled else { return }
            holdTask = nil
            delete()
        }
    }

    private func releaseHold() {
        guard let holdTask else { return }
        holdTask.cancel()
        self.holdTask = nil
        removed = 0
        withAnimation(.easeOut(duration: 0.25)) { holdProgress = 0 }
    }

    /// One drawing at a time, the last one gone as the time runs out.
    private func takeDrawingsDown(over seconds: Double) async {
        let clock = ContinuousClock()
        let start = clock.now
        for index in FridgeWithDrawings.papers.indices where index >= removed {
            try? await clock.sleep(until: start + .seconds((0.02 + Double(index) * 0.112) * seconds))
            guard !Task.isCancelled else { return }
            removed = index + 1
        }
        try? await clock.sleep(until: start + .seconds(seconds))
    }

    private func delete() {
        Task { await viewModel.delete(authService: authService, restoreViewModel: restoreViewModel) }
    }

    private func stageChanged(to stage: AccountDeletionViewModel.Stage) {
        AccessibilityNotification.ScreenChanged().post()
        switch stage {
        case .deleting:
            removed = FridgeWithDrawings.papers.count
        case .removing:
            holdTask = Task {
                // Let the fridge settle in the middle first.
                try? await Task.sleep(for: .seconds(0.7))
                await takeDrawingsDown(over: Self.removeSeconds)
                holdTask = nil
            }
        case .warning, .noConnection, .notConfirmed, .signInExpired:
            holdProgress = 0
            removed = 0
        case .done:
            Task {
                // The sign-in screen appears underneath before this one fades.
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.easeInOut(duration: reduceMotion ? 0.3 : 0.8)) {
                    hasLeft = true
                } completion: {
                    viewModel.finish()
                }
            }
        }
    }
}
