import Foundation
import Testing
@testable import AsideCore

@Suite struct StorageTests {
    func filled() throws -> AppState {
        let plan = shoes()
        var book = try book(free: 500, plan)
        try book.setAside(entry(80), for: plan.id)
        try book.add(Schedule(kind: .topUp(plan: plan.id), amount: cash(10), reason: "", cadence: .weekly, start: today))
        _ = book.run(through: today, at: now)
        return AppState(book: book)
    }

    @Test func comesBackTheSame() async throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = StateStore(directory: folder, currency: .dollar)
        #expect(try await store.load().origin == .fresh)
        let state = try filled()
        try await store.save(state)
        let loaded = try await StateStore(directory: folder, currency: .dollar).load()
        #expect(loaded == StateLoad(state: state, origin: .saved))
    }

    @Test func neverSavesOverABookItHasNotRead() async throws {
        let store = StateStore(directory: temporaryFolder(), currency: .dollar)
        await #expect(throws: StateStoreProblem.saveBeforeLoad) { try await store.save(try filled()) }
    }

    @Test func aDamagedFileFallsBackAndIsKept() async throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = StateStore(directory: folder, currency: .dollar)
        _ = try await store.load()
        let state = try filled()
        try await store.save(state)
        try await store.save(state)
        try Data("{".utf8).write(to: folder.appending(path: "book.json"))
        let loaded = try await store.load()
        #expect(loaded == StateLoad(state: state, origin: .recoveredFromBackup))
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names.contains { $0.hasPrefix("book.damaged-") })
    }

    @Test func refusesAFileFromANewerApp() async throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"version":9}"#.utf8).write(to: folder.appending(path: "book.json"))
        let store = StateStore(directory: folder, currency: .dollar)
        await #expect(throws: StateStoreProblem.madeByNewerVersion(9)) { try await store.load() }
        await #expect(throws: StateStoreProblem.saveBeforeLoad) { try await store.save(try filled()) }
    }

    @Test func sweepsOnlyOldPhotosNothingUses() async throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = PhotoFiles(directory: folder)
        let used = try await files.add(Data([1]))
        let unused = try await files.add(Data([2]), cutout: Data([3]))
        try await files.sweep(keeping: [used], olderThan: .distantPast)
        #expect(FileManager.default.fileExists(atPath: files.url(for: unused).path))
        try await files.sweep(keeping: [used], olderThan: .distantFuture)
        #expect(FileManager.default.fileExists(atPath: files.url(for: used).path))
        #expect(!FileManager.default.fileExists(atPath: files.url(for: unused).path))
        #expect(!FileManager.default.fileExists(atPath: files.cutoutURL(for: unused).path))
    }
}
