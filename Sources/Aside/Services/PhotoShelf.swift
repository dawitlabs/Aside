import AsideCore
import UIKit

/// Keeps photos on disk and the ones on screen in memory.
final class PhotoShelf {
    private let files: PhotoFiles
    private let memory = NSCache<NSString, UIImage>()
    private var hues: [Photo: Hue] = [:]

    init(files: PhotoFiles) {
        self.files = files
        memory.totalCostLimit = 120_000_000
    }

    func picture(_ photo: Photo) -> Picture? {
        if let cutout = image(files.cutoutURL(for: photo)) { return Picture(image: cutout, isCutout: true) }
        return image(files.url(for: photo)).map { Picture(image: $0, isCutout: false) }
    }

    func hue(_ photo: Photo) -> Hue {
        if let known = hues[photo] { return known }
        guard let picture = picture(photo) else { return Hue(name: "") }
        let hue = Hue(of: picture.image)
        hues[photo] = hue
        return hue
    }

    func original(_ photo: Photo) -> UIImage? { image(files.url(for: photo)) }

    func noticePicture(_ photo: Photo) -> URL {
        let cutout = files.cutoutURL(for: photo)
        return FileManager.default.fileExists(atPath: cutout.path) ? cutout : files.url(for: photo)
    }

    func add(_ lifted: LiftedPhoto) async throws -> Photo { try await files.add(lifted.jpeg, cutout: lifted.cutout) }

    func savedFiles(for photos: Set<Photo>) async -> [URL] { await files.files(for: photos) }

    func takeIn(_ folder: URL) async throws { try await files.takeIn(folder) }

    /// A day's grace, so a photo in a form that is still open is never deleted.
    func sweep(keeping used: Set<Photo>) async {
        try? await files.sweep(keeping: used, olderThan: .now.addingTimeInterval(-86_400))
    }

    private func image(_ url: URL) -> UIImage? {
        let key = url.lastPathComponent as NSString
        if let kept = memory.object(forKey: key) { return kept }
        guard let image = UIImage(contentsOfFile: url.path)?.preparingForDisplay() else { return nil }
        memory.setObject(image, forKey: key, cost: Int(image.size.width * image.size.height * image.scale * image.scale) * 4)
        return image
    }
}

struct Picture {
    let image: UIImage
    let isCutout: Bool
}
