import Foundation

public actor PhotoFiles {
    private let directory: URL

    public init(directory: URL) { self.directory = directory }

    public nonisolated func url(for photo: Photo) -> URL { directory.appending(path: "\(photo.id.uuidString).jpg") }

    /// The object on its own, with the background removed. Photos without a clear object have none.
    public nonisolated func cutoutURL(for photo: Photo) -> URL { directory.appending(path: "\(photo.id.uuidString).png") }

    public func add(_ jpeg: Data, cutout: Data? = nil) throws -> Photo {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let photo = Photo()
        try cutout?.write(to: cutoutURL(for: photo), options: .atomic)
        try jpeg.write(to: url(for: photo), options: .atomic)
        return photo
    }

    /// The files that exist for these photos.
    public func files(for photos: Set<Photo>) -> [URL] {
        photos.flatMap { [url(for: $0), cutoutURL(for: $0)] }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Takes in photos unpacked from a backup. Ones that are already here stay.
    public func takeIn(_ folder: URL) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        for file in try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            let target = directory.appending(path: file.lastPathComponent)
            if !manager.fileExists(atPath: target.path) { try manager.moveItem(at: file, to: target) }
        }
    }

    /// Deletes photos nothing refers to. Recent ones stay, because a form that is still open may be using them.
    public func sweep(keeping used: Set<Photo>, olderThan cutoff: Date) throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return }
        let names = Set(used.map(\.id.uuidString))
        for file in try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) {
            guard !names.contains(file.deletingPathExtension().lastPathComponent) else { continue }
            let changed = try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let changed, changed < cutoff { try manager.removeItem(at: file) }
        }
    }
}
