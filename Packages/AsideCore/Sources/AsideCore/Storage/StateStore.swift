import Foundation

public struct StateLoad: Equatable, Sendable {
    public enum Origin: Equatable, Sendable { case fresh, saved, recoveredFromBackup, startedOver }

    public let state: AppState
    public let origin: Origin
}

public enum StateStoreProblem: Error, Equatable, Sendable {
    case madeByNewerVersion(Int)
    case saveBeforeLoad
}

public actor StateStore {
    private struct Header: Decodable { let version: Int }

    private let file: URL
    private let backup: URL
    private let newState: AppState
    private var hasLoaded = false

    public init(directory: URL, currency: Currency) {
        file = directory.appending(path: "book.json")
        backup = directory.appending(path: "book.backup.json")
        newState = AppState(book: Book(currency: currency))
    }

    public func load() throws -> StateLoad {
        hasLoaded = false
        let loaded = try read()
        hasLoaded = true
        return loaded
    }

    /// Refuses until a load has worked, so a failed read can never be followed by an empty book written over a real one.
    public func save(_ state: AppState) throws {
        guard hasLoaded else { throw StateStoreProblem.saveBeforeLoad }
        let data = try JSONEncoder().encode(state)
        if FileManager.default.fileExists(atPath: file.path) {
            try Data(contentsOf: file).write(to: backup, options: .atomic)
        }
        try data.write(to: file, options: .atomic)
    }

    private func read() throws -> StateLoad {
        let manager = FileManager.default
        try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let hasFile = manager.fileExists(atPath: file.path)
        if hasFile, let state = try decode(file) { return StateLoad(state: state, origin: .saved) }
        if manager.fileExists(atPath: backup.path), let state = try decode(backup) {
            if hasFile { try keepDamagedFile() }
            return StateLoad(state: state, origin: .recoveredFromBackup)
        }
        guard hasFile else { return StateLoad(state: newState, origin: .fresh) }
        try keepDamagedFile()
        return StateLoad(state: newState, origin: .startedOver)
    }

    private func decode(_ url: URL) throws -> AppState? {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        if let header = try? decoder.decode(Header.self, from: data), header.version > AppState.currentVersion {
            throw StateStoreProblem.madeByNewerVersion(header.version)
        }
        return try? decoder.decode(AppState.self, from: data).upgraded()
    }

    private func keepDamagedFile() throws {
        let name = "book.damaged-\(UUID().uuidString).json"
        try FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appending(path: name))
    }
}
