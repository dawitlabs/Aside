import AsideCore
import Foundation

struct OpenedBackup {
    let state: AppState
    let photos: URL
}

extension AppModel {
    func makeBackup() async throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = String(format: "Aside %04d-%02d-%02d.asidebackup", today.year, today.month, today.day)
        let file = folder.appending(path: name)
        try await Self.pack(state, photos: shelf.savedFiles(for: book.photos), to: file)
        return file
    }

    func openBackup(_ file: URL) async throws -> OpenedBackup {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        return OpenedBackup(state: try await Self.unpack(file, photosTo: folder), photos: folder)
    }

    @concurrent
    private static func pack(_ state: AppState, photos: [URL], to file: URL) async throws {
        try BackupFile.write(state, photos: photos, to: file)
    }

    @concurrent
    private static func unpack(_ file: URL, photosTo folder: URL) async throws -> AppState {
        let isScoped = file.startAccessingSecurityScopedResource()
        defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
        return try BackupFile.read(file, photosTo: folder)
    }
}
