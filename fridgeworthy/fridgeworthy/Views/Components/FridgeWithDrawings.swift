import SwiftUI

/// The fridge with eight stand-in drawings that can leave one at a time.
struct FridgeWithDrawings: View {
    struct Paper {
        let x, y, angle, exitX: CGFloat
    }

    /// Placed for a fridge 306 points tall.
    static let papers = [
        Paper(x: 29, y: 38, angle: -5, exitX: -120), Paper(x: 83, y: 34, angle: 4, exitX: -30),
        Paper(x: 19, y: 141, angle: -4, exitX: -150), Paper(x: 68, y: 137, angle: 3, exitX: 40),
        Paper(x: 116, y: 142, angle: -3, exitX: 140), Paper(x: 20, y: 211, angle: 4, exitX: -130),
        Paper(x: 69, y: 213, angle: -4, exitX: -40), Paper(x: 117, y: 208, angle: 5, exitX: 130),
    ]
    static let aspectRatio: CGFloat = 181.0 / 306.0

    let height: CGFloat
    /// How many drawings have left, top to bottom.
    let removed: Int
    var isFaint = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let scale = height / 306
        Image("FWFridge")
            .renderingMode(.template)
            .resizable()
            .frame(width: height * Self.aspectRatio, height: height)
            .foregroundStyle(FW.Color.onboardingInk)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(Self.papers.indices, id: \.self) { index in
                        paper(index, scale: scale)
                    }
                }
            }
            .accessibilityHidden(true)
    }

    private func paper(_ index: Int, scale: CGFloat) -> some View {
        let paper = Self.papers[index]
        let isGone = index < removed
        let flies = isGone && !reduceMotion
        return Image("FWFridgePaper\(index + 1)")
            .resizable()
            .frame(width: 44 * scale, height: 52 * scale)
            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
            .rotationEffect(.degrees(paper.angle + (flies ? (index.isMultiple(of: 2) ? 26 : -26) : 0)))
            .offset(
                x: (paper.x + (flies ? paper.exitX : 0)) * scale,
                y: (paper.y - (flies ? 300 : 0)) * scale
            )
            // A small tug down, then up and away.
            .animation(
                flies ? .timingCurve(0.5, -0.35, 0.8, 0.55, duration: 0.5) : .timingCurve(0.2, 0.8, 0.3, 1, duration: 0.55),
                value: flies
            )
            .opacity(isGone ? 0 : isFaint ? 0.3 : 1)
            .animation(flies ? .easeInOut(duration: 0.14).delay(0.34) : .easeInOut(duration: 0.4), value: isGone)
            .animation(.easeInOut(duration: 0.4), value: isFaint)
    }
}
