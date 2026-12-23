import Foundation

public struct AppState: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public private(set) var version = currentVersion
    public var book: Book
    public var notices = NoticeSettings()
    /// False until someone has said how much money they have.
    public var hasStarted = false

    public init(book: Book) { self.book = book }
}
