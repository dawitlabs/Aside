import Foundation

/// The folder a shortcut writes bank messages to. Files are moved out before they are read, so a message that arrives meanwhile starts a new one.
public actor BankInbox {
    public struct Drop: Sendable {
        public let file: URL
        public let text: String
    }

    private let folder: URL
    private let taken: URL

    public init(folder: URL, taken: URL) {
        self.folder = folder
        self.taken = taken
    }

    public func open() throws {
        for place in [folder, taken] { try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true) }
    }

    /// Includes files from an earlier time that were read but never saved.
    public func collect() throws -> [Drop] {
        try open()
        let manager = FileManager.default
        // Only text files are touched. Anything else someone puts here is theirs.
        for file in try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.pathExtension.lowercased() == "txt" {
            try manager.moveItem(at: file, to: taken.appending(path: "\(UUID().uuidString).txt"))
        }
        return try manager.contentsOfDirectory(at: taken, includingPropertiesForKeys: nil).compactMap { file in
            guard let data = try? Data(contentsOf: file) else { return nil }
            return Drop(file: file, text: String(decoding: data, as: UTF8.self))
        }
    }

    public func clear(_ files: [URL]) {
        for file in files { try? FileManager.default.removeItem(at: file) }
    }
}
