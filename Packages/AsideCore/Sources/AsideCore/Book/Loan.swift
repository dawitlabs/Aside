import Foundation

public struct Loan: Identifiable, Codable, Hashable, Sendable {
    public enum Direction: String, Codable, Sendable { case lent, borrowed }

    public let id: UUID
    public let direction: Direction
    public let person: String
    public let reason: String
    /// When it should be paid back.
    public let day: LocalDay?
    public let createdOn: LocalDay
    /// Set when whatever is left will never be paid back.
    public internal(set) var isForgiven = false

    public init(id: UUID = UUID(), direction: Direction, person: String, reason: String, day: LocalDay?, createdOn: LocalDay) {
        self.id = id
        self.direction = direction
        self.person = person
        self.reason = reason
        self.day = day
        self.createdOn = createdOn
    }
}

extension Book {
    /// What still has to be paid back.
    public func left(of loan: Loan) -> Money {
        guard !loan.isForgiven else { return .zero }
        let open = moves.filter { $0.loan == loan.id }.map { move in
            switch move.kind {
            case .loanOut, .borrowed: move.amount
            default: -move.amount
            }
        }
        return max(open.total(), .zero)
    }

    public func openLoans(_ direction: Loan.Direction) -> [Loan] {
        loans.filter { $0.direction == direction && left(of: $0) > .zero }
            .sorted { ($0.day ?? .distantFuture, $0.createdOn) < ($1.day ?? .distantFuture, $1.createdOn) }
    }
}
