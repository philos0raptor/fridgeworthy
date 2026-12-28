import SwiftUI

/// Tells the parent how bringing their saved art back is going.
struct RestoreNoticeView: View {
    let hasChildren: Bool
    /// Read here rather than passed in, so progress doesn't redraw the calendar.
    @Environment(RestoreViewModel.self) private var restoreViewModel

    var body: some View {
        if let notice = restoreViewModel.homeNotice(hasChildren: hasChildren) {
            pill(notice)
                .padding(.horizontal, 24)
                .padding(.top, 18)
        }
    }

    private func pill(_ notice: RestorePolicy.HomeNotice) -> some View {
        HStack(spacing: 12) {
            switch notice {
            case .checking:
                ProgressView()
                message("Looking for your family’s art…")
            case .downloading(let done, let total):
                ProgressView()
                message("Bringing back \(done) of \(total) \(noun(total))")
            case .couldNotCheck:
                message("We couldn’t check for saved art.")
                retryButton
            case .stillWaiting(let count):
                message("\(count) \(noun(count)) still to download")
                retryButton
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .background(FW.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(FW.Font.body(14, weight: .medium))
            .foregroundStyle(FW.Color.onboardingInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var retryButton: some View {
        Button("Try again") { restoreViewModel.start() }
            .font(FW.Font.body(14, weight: .bold))
            .foregroundStyle(FW.Color.onboardingInk)
            .underline()
            .frame(minHeight: 44)
    }

    private func noun(_ count: Int) -> String { count == 1 ? "drawing" : "drawings" }
}
