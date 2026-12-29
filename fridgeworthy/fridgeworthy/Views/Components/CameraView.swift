import SwiftUI
import UIKit

/// The system camera, full screen and held in portrait on iPhone.
///
/// `UIImagePickerController` supports portrait only. If the interface rotates around it,
/// the preview and controls are laid out in the wrong places. The phone can still be turned
/// sideways: the system camera turns its own icons and saves the photo the right way up.
struct CameraView: View {
    var onImageCaptured: (UIImage) -> Void

    @State private var isPortrait = false
    @State private var stoppedWaiting = false

    private var canShowPicker: Bool {
        UIDevice.current.userInterfaceIdiom != .phone || isPortrait || stoppedWaiting
    }

    var body: some View {
        ZStack {
            Color.black
            // A picker created before the turn to portrait finishes keeps its landscape layout.
            if canShowPicker {
                CameraPicker(onImageCaptured: onImageCaptured)
            }
        }
        .ignoresSafeArea()
        .onGeometryChange(for: Bool.self) { $0.size.height > $0.size.width } action: { portrait in
            if portrait { isPortrait = true }
        }
        .onAppear { OrientationLock.setPortraitLocked(true) }
        .onDisappear { OrientationLock.setPortraitLocked(false) }
        .task {
            // Never leave a black screen with no Cancel button if the turn is refused.
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { stoppedWaiting = true }
        }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    var onImageCaptured: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = ["public.image"]
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onImageCaptured: onImageCaptured)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImageCaptured: (UIImage) -> Void

        init(onImageCaptured: @escaping (UIImage) -> Void) {
            self.onImageCaptured = onImageCaptured
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                onImageCaptured(image)
            }
            picker.dismiss(animated: true)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}
