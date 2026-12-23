import Foundation

public struct AppState: Codable, Equatable, Sendable {
    public static let currentVersion = 3

    public private(set) var version = currentVersion
    public var book: Book
    public var notices = NoticeSettings()
    /// False until someone has said how much money they have.
    public var hasStarted = false
    /// The last currency used besides the book's own.
    public var otherCurrency: Currency?
    public var asksForFace: Bool?
    /// The salary that was already shared out, or skipped.
    public var sharedSalary: Move.ID?
    var bankLog: BankLog?

    public init(book: Book) { self.book = book }

    /// Marks an older save as this version, so an older app refuses it instead of dropping what it does not know.
    func upgraded() -> AppState {
        var next = self
        if version < 3 { next.book.takeBorrowedMoneyOut() }
        next.version = Self.currentVersion
        return next
    }
}
