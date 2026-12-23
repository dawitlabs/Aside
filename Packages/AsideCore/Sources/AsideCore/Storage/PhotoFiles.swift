import Foundation

public actor PhotoFiles {
    private let directory: URL

    public init(directory: URL) { self.directory = directory }

    public nonisolated func url(for photo: Photo) -> URL { directory.appending(path: "\(photo.id.uuidString).jpg") }

    public func add(_ jpeg: Data) throws -> Photo {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let photo = Photo()
        try jpeg.write(to: url(for: photo), options: .atomic)
        return photo
    }

    /// Deletes photos nothing refers to. Recent ones stay, because a form that is still open may be using them.
    public func sweep(keeping used: Set<Photo>, olderThan cutoff: Date) throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return }
        let names = Set(used.map { url(for: $0).lastPathComponent })
        for file in try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) {
            guard file.pathExtension == "jpg", !names.contains(file.lastPathComponent) else { continue }
            let changed = try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let changed, changed < cutoff { try manager.removeItem(at: file) }
        }
    }
}
