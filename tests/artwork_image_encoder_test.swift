import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

/// Random noise is the worst case for JPEG, so it exercises the byte cap.
private func noiseImage(width: Int, height: Int) -> CGImage {
    var generator = SystemRandomNumberGenerator()
    var pixels = [UInt64](repeating: 0, count: width * height / 2)
    for index in pixels.indices { pixels[index] = generator.next() }
    let data = pixels.withUnsafeBytes { Data($0) }
    return CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: CGDataProvider(data: data as CFData)!, decode: nil,
        shouldInterpolate: false, intent: .defaultIntent
    )!
}

private func photo(_ type: UTType, gps: Bool) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
    var properties: [CFString: Any] = [kCGImagePropertyOrientation: 6]
    if gps {
        properties[kCGImagePropertyGPSDictionary] = [
            kCGImagePropertyGPSLatitude: 12.5, kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 45.25, kCGImagePropertyGPSLongitudeRef: "E",
        ] as [CFString: Any]
    }
    CGImageDestinationAddImage(destination, noiseImage(width: 64, height: 48), properties as CFDictionary)
    precondition(CGImageDestinationFinalize(destination))
    return data as Data
}

private func properties(_ data: Data) -> [CFString: Any] {
    let source = CGImageSourceCreateWithData(data as CFData, nil)!
    return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [CFString: Any]
}

@main
enum ArtworkImageEncoderTests {
    static func main() {
        // Sizing: large images shrink to the edge limit, small ones are never enlarged.
        let landscape = ArtworkImageEncoder.targetSize(for: CGSize(width: 4032, height: 3024))
        expect(landscape == CGSize(width: 2560, height: 1920), "large images fit the edge limit, got \(landscape)")
        let small = ArtworkImageEncoder.targetSize(for: CGSize(width: 800, height: 600))
        expect(small == CGSize(width: 800, height: 600), "small images keep their size")

        // Byte cap holds for the hardest possible content at the largest size.
        let jpeg = ArtworkImageEncoder.jpeg(from: noiseImage(width: 2560, height: 2560))
        expect(jpeg != nil, "worst-case image encodes")
        expect(jpeg!.count <= ArtworkImageEncoder.maxBytes, "worst-case image stays under the cap, got \(jpeg!.count)")
        expect(jpeg!.starts(with: [0xFF, 0xD8]), "prepared images are JPEG")
        expect(ArtworkImageEncoder.maxBytes * 16 <= 48_000_000, "16 images fit the generator's 48 MB limit")

        for type in [UTType.jpeg, .png, .heic] {
            let tagged = photo(type, gps: true)
            expect(ArtworkImageEncoder.containsLocation(tagged), "\(type) fixture has a location")
            guard let clean = ArtworkImageEncoder.strippingLocation(from: tagged) else {
                expect(false, "\(type) can be cleaned"); return
            }
            expect(!ArtworkImageEncoder.containsLocation(clean), "\(type) location is removed")
            expect(clean.range(of: Data("GPSLatitude".utf8)) == nil, "\(type) has no location left in XMP")
            let after = properties(clean)
            expect(after[kCGImagePropertyOrientation] as? Int == 6, "\(type) keeps its orientation")
            expect(after[kCGImagePropertyPixelWidth] as? Int == 64, "\(type) keeps its resolution")
            let format = CGImageSourceGetType(CGImageSourceCreateWithData(clean as CFData, nil)!)! as String
            expect(format == type.identifier, "\(type) keeps its format, got \(format)")
        }

        let untagged = photo(.jpeg, gps: false)
        expect(ArtworkImageEncoder.strippingLocation(from: untagged) == untagged, "photos without a location are untouched")
        expect(ArtworkImageEncoder.strippingLocation(from: Data("not an image".utf8)) == nil, "unreadable data is refused, never passed through")
        print("artwork image encoder tests passed")
    }
}
