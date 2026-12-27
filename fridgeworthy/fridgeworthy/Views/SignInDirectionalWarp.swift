import SwiftUI

/// A rippling diagonal reveal of the home screen beneath the sign-in view.
struct SignInDirectionalWarp: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let width = rect.width
        let height = rect.height
        let amplitude = width * 0.07
        let envelope = sin(.pi * progress)

        func leadingEdge(at y: CGFloat) -> CGFloat {
            let verticalPosition = y / max(height, 1)
            let travel = -amplitude + progress * (width + 2 * amplitude)
            let diagonal = (verticalPosition - 0.5) * amplitude * 1.7 * envelope
            let ripple = sin(verticalPosition * 5 * .pi - progress * 3 * .pi)
                * amplitude * envelope
            return travel + diagonal + ripple
        }

        var path = Path()
        path.move(to: CGPoint(x: leadingEdge(at: 0), y: 0))
        for step in 1...64 {
            let y = height * CGFloat(step) / 64
            path.addLine(to: CGPoint(x: leadingEdge(at: y), y: y))
        }
        path.addLine(to: CGPoint(x: width, y: height))
        path.addLine(to: CGPoint(x: width, y: 0))
        path.closeSubpath()
        return path
    }
}
