import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// Turns artwork photos into files that are safe to store and upload.
enum ArtworkImageEncoder {
    /// Longest edge of a prepared image: sharp on a phone, far below Claude's 8000 px limit.
    static let maxEdge: CGFloat = 2560

    /// The wallpaper generator accepts up to 16 images and 48 MB in total. This also keeps
    /// each image under Claude's 10 MB base64 limit.
    static let maxBytes = 3_000_000

    static func targetSize(for size: CGSize) -> CGSize {
        let scale = min(1, maxEdge / max(size.width, size.height, 1))
        return CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
    }

    /// Encodes an upright image as JPEG, lowering quality and then size until it fits the cap.
    static func jpeg(from image: CGImage) -> Data? {
        var current = image
        while true {
            for quality in [0.85, 0.7, 0.55] {
                guard let data = encode(current, quality: quality) else { return nil }
                if data.count <= maxBytes { return data }
            }
            guard let smaller = scaled(current, by: 0.75) else { return nil }
            current = smaller
        }
    }

    /// Removes location data while keeping resolution, orientation, and format.
    /// Returns nil when the result cannot be shown to be clean, so callers never store or
    /// upload a photo that might still carry a family's location.
    static func strippingLocation(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source),
              CGImageSourceGetCount(source) > 0 else { return nil }
        guard containsLocation(data) else { return data }

        // Rewrites metadata without recompressing, for the formats that support it.
        let lossless = NSMutableData()
        if let destination = CGImageDestinationCreateWithData(lossless, type, 1, nil) {
            // Excluding GPS on its own discards all other metadata, including orientation.
            var options: [CFString: Any] = [kCGImageMetadataShouldExcludeGPS: true]
            options[kCGImageDestinationMetadata] = CGImageSourceCopyMetadataAtIndex(source, 0, nil)
            if CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, nil),
               !containsLocation(lossless as Data),
               orientation(of: lossless as Data) == orientation(of: data) {
                return lossless as Data
            }
        }

        let reencoded = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(reencoded, type, 1, nil) else { return nil }
        let options = [
            kCGImagePropertyGPSDictionary: kCFNull as Any,
            kCGImageMetadataShouldExcludeGPS: true,
            kCGImageDestinationLossyCompressionQuality: 0.95,
        ] as CFDictionary
        CGImageDestinationAddImageFromSource(destination, source, CGImageSourceGetPrimaryImageIndex(source), options)
        guard CGImageDestinationFinalize(destination), !containsLocation(reencoded as Data) else { return nil }
        return reencoded as Data
    }

    static func containsLocation(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        for index in 0..<CGImageSourceGetCount(source) {
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            if properties?[kCGImagePropertyGPSDictionary] != nil { return true }
            if let metadata = CGImageSourceCopyMetadataAtIndex(source, index, nil),
               CGImageMetadataCopyTagWithPath(metadata, nil, "exif:GPSLatitude" as CFString) != nil {
                return true
            }
        }
        return false
    }

    private static func orientation(of data: Data) -> Int {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return 1 }
        return properties[kCGImagePropertyOrientation] as? Int ?? 1
    }

    private static func encode(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(
            destination, image,
            [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        )
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    private static func scaled(_ image: CGImage, by factor: Double) -> CGImage? {
        let width = Int(Double(image.width) * factor)
        let height = Int(Double(image.height) * factor)
        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}

#if canImport(UIKit)
extension ArtworkImageEncoder {
    /// Redrawing bakes in the orientation, drops all metadata, and puts any transparency on white.
    static func preparedJPEG(from image: UIImage) -> Data? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard pixels.width > 0, pixels.height > 0 else { return nil }
        let size = targetSize(for: pixels)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cgImage = upright.cgImage else { return nil }
        return jpeg(from: cgImage)
    }
}
#endif
