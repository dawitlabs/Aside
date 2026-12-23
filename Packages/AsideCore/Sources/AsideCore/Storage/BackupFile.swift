import Foundation

/// Everything in one file: a short header with the money, then the photos one after another.
public enum BackupFile {
    public enum Problem: Error, Equatable, Sendable { case notABackup, damaged, madeByNewerVersion }

    private struct Header: Codable {
        struct Item: Codable {
            let name: String
            let size: Int
        }

        let version: Int
        let state: Data
        let photos: [Item]
    }

    private static let mark = Data("ASIDE-BACKUP-1\n".utf8)
    private static let largestHeader = 64_000_000
    private static let chunk = 1 << 20

    public static func write(_ state: AppState, photos: [URL], to file: URL) throws {
        let manager = FileManager.default
        let items = try photos.map { url in
            Header.Item(name: url.lastPathComponent, size: try manager.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0)
        }
        let header = try JSONEncoder().encode(Header(version: AppState.currentVersion, state: JSONEncoder().encode(state), photos: items))
        try? manager.removeItem(at: file)
        guard manager.createFile(atPath: file.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let out = try FileHandle(forWritingTo: file)
        defer { try? out.close() }
        try out.write(contentsOf: mark + withUnsafeBytes(of: UInt64(header.count).bigEndian) { Data($0) } + header)
        for (url, item) in zip(photos, items) {
            let source = try FileHandle(forReadingFrom: url)
            defer { try? source.close() }
            try copy(item.size, from: source, to: out)
        }
    }

    /// Unpacks the photos into `folder`, which should be empty. The caller moves them once everything has been read.
    public static func read(_ file: URL, photosTo folder: URL) throws -> AppState {
        let source = try FileHandle(forReadingFrom: file)
        defer { try? source.close() }
        guard try source.read(upToCount: mark.count) == mark else { throw Problem.notABackup }
        guard let length = try source.read(upToCount: 8), length.count == 8 else { throw Problem.damaged }
        let size = length.reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        guard size > 0, size <= largestHeader, let raw = try source.read(upToCount: Int(size)), raw.count == Int(size) else { throw Problem.damaged }
        guard let header = try? JSONDecoder().decode(Header.self, from: raw) else { throw Problem.damaged }
        guard header.version <= AppState.currentVersion else { throw Problem.madeByNewerVersion }
        guard let state = try? JSONDecoder().decode(AppState.self, from: header.state) else { throw Problem.damaged }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in header.photos {
            guard isPhotoName(item.name), item.size >= 0 else { throw Problem.damaged }
            let target = folder.appending(path: item.name)
            guard FileManager.default.createFile(atPath: target.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
            let out = try FileHandle(forWritingTo: target)
            defer { try? out.close() }
            try copy(item.size, from: source, to: out)
        }
        return state.upgraded()
    }

    /// A name from a file someone else could have made must never point outside the photo folder.
    private static func isPhotoName(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 2 && ["jpg", "png"].contains(parts[1]) && UUID(uuidString: String(parts[0])) != nil
    }

    private static func copy(_ size: Int, from source: FileHandle, to target: FileHandle) throws {
        var left = size
        while left > 0 {
            guard let part = try source.read(upToCount: min(left, chunk)), !part.isEmpty else { throw Problem.damaged }
            try target.write(contentsOf: part)
            left -= part.count
        }
    }
}
