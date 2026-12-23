import SwiftUI
import UIKit

/// The colour of a thing, as a place on the colour wheel. Black, white and grey things have none.
struct Hue {
    let angle: Double?

    init(name: String) {
        let wheel = [0.63, 0.08, 0.42, 0.95, 0.53, 0.76]
        angle = wheel[name.lowercased().unicodeScalars.reduce(0) { $0 + Int($1.value) } % wheel.count]
    }

    /// The strongest colours in the photo decide, so a red shoe with a white sole is red.
    init(of image: UIImage) {
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { bytes in
            guard let picture = image.cgImage, let canvas = CGContext(
                data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            canvas.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn else { angle = nil; return }
        var x = 0.0, y = 0.0, strength = 0.0, area = 0.0
        for start in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = Double(pixels[start + 3]) / 255
            guard alpha > 0.5 else { continue }
            let parts = (0..<3).map { min(Double(pixels[start + $0]) / 255 / alpha, 1) }
            let most = max(parts[0], parts[1], parts[2]), spread = most - min(parts[0], parts[1], parts[2])
            area += 1
            guard spread > 0.02 else { continue }
            let sixth = most == parts[0] ? (parts[1] - parts[2]) / spread : most == parts[1] ? 2 + (parts[2] - parts[0]) / spread : 4 + (parts[0] - parts[1]) / spread
            let weight = spread * spread
            x += cos(sixth * .pi / 3) * weight
            y += sin(sixth * .pi / 3) * weight
            strength += weight
        }
        guard area > 0, strength / area > 0.012 else { angle = nil; return }
        let turn = atan2(y, x) / (2 * .pi)
        angle = turn < 0 ? turn + 1 : turn
    }
}

extension Color {
    /// Pale by day and deep by night, so that text and the thing itself stay clear on it.
    static func tint(_ hue: Hue) -> Color {
        guard let angle = hue.angle else { return Color(light: 0xC3C5CA, dark: 0x44474D) }
        let day = UIColor(hue: angle, saturation: 0.25, brightness: 0.95, alpha: 1), night = UIColor(hue: angle, saturation: 0.74, brightness: 0.37, alpha: 1)
        return Color(uiColor: UIColor { @Sendable traits in traits.userInterfaceStyle == .dark ? night : day })
    }
}
