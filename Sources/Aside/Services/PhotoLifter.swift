import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Vision

/// A photo ready to save, plus where its object sits, from 0 to 1 with the origin at the top left.
nonisolated struct LiftedPhoto: Sendable {
    let jpeg: Data
    let cutout: Data?
    let objectFrame: CGRect?
}

/// Finds the main object in a photo and removes the background, on the phone itself.
nonisolated enum PhotoLifter {
    enum Problem: Error { case unreadable }

    private static let longestSide = 1400
    private static let smallestShare = 0.03

    @concurrent
    static func lift(_ data: Data, findsObject: Bool = true) async throws -> LiftedPhoto {
        guard let photo = read(data), let jpeg = encode(photo, as: .jpeg) else { throw Problem.unreadable }
        guard findsObject, let (cutout, frame) = try? object(in: photo), let png = encode(cutout, as: .png) else {
            return LiftedPhoto(jpeg: jpeg, cutout: nil, objectFrame: nil)
        }
        return LiftedPhoto(jpeg: jpeg, cutout: png, objectFrame: frame)
    }

    private static func read(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Writing pixels only also drops the place and time stored in the original photo.
    private static func encode(_ image: CGImage, as type: UTType) -> Data? {
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(target) ? data as Data : nil
    }

    private static func object(in photo: CGImage) throws -> (CGImage, CGRect)? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: photo)
        try handler.perform([request])
        guard let result = request.results?.first, !result.allInstances.isEmpty else { return nil }
        let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: false)
        let masked = CIImage(cvPixelBuffer: buffer)
        guard let image = CIContext().createCGImage(masked, from: masked.extent), let frame = bounds(of: image) else { return nil }
        guard frame.width * frame.height >= smallestShare else { return nil }
        let size = CGSize(width: image.width, height: image.height)
        let pixels = CGRect(
            x: frame.minX * size.width, y: frame.minY * size.height,
            width: frame.width * size.width, height: frame.height * size.height
        ).integral
        return image.cropping(to: pixels).map { ($0, frame) }
    }

    /// Reads the see-through part of a small copy to find where the object starts and ends.
    private static func bounds(of image: CGImage) -> CGRect? {
        let side = 240
        var alpha = [UInt8](repeating: 0, count: side * side)
        let drew = alpha.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drew else { return nil }
        var left = side, right = -1, top = side, bottom = -1
        for y in 0..<side {
            for x in 0..<side where alpha[y * side + x] > 24 {
                left = min(left, x); right = max(right, x)
                top = min(top, y); bottom = max(bottom, y)
            }
        }
        guard right >= left, bottom >= top else { return nil }
        let unit = 1 / CGFloat(side)
        return CGRect(
            x: CGFloat(left) * unit, y: CGFloat(top) * unit,
            width: CGFloat(right - left + 1) * unit, height: CGFloat(bottom - top + 1) * unit
        )
    }
}
