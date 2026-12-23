import Foundation

public enum Category: String, Codable, CaseIterable, Hashable, Sendable {
    case groceries, eatingOut, transport, home, bills, health, fun, clothes, gifts, other
}

public struct Move: Identifiable, Codable, Hashable, Sendable {
    public enum Kind: Codable, Hashable, Sendable {
        case income
        case expense(Category)
        case setAside(plan: Plan.ID)
        case putBack(plan: Plan.ID)
        case purchase(plan: Plan.ID, fromSetAside: Money)
        /// Money handed over: lent to someone, or paid back to them.
        case loanOut(Loan.ID)
        /// Money received: borrowed from someone, or paid back by them.
        case loanIn(Loan.ID)
        /// Brings the free balance in line with what is really there. The only kind whose amount can be negative.
        case correction
    }

    public let id: UUID
    public var kind: Kind
    public var amount: Money
    public var reason: String
    public var photos: [Photo]
    public var day: LocalDay
    public let loggedAt: Date
    public let schedule: Schedule.ID?
    public var original: Original?

    public var plan: Plan.ID? {
        switch kind {
        case .setAside(let plan), .putBack(let plan), .purchase(let plan, _): plan
        case .income, .expense, .correction, .loanOut, .loanIn: nil
        }
    }

    public var loan: Loan.ID? {
        switch kind {
        case .loanOut(let loan), .loanIn(let loan): loan
        case .income, .expense, .setAside, .putBack, .purchase, .correction: nil
        }
    }

    public var changeInFree: Money {
        switch kind {
        case .income, .putBack, .correction, .loanIn: amount
        case .expense, .setAside, .loanOut: -amount
        case .purchase(_, let fromSetAside): fromSetAside - amount
        }
    }

    var changeInSetAside: Money {
        switch kind {
        case .setAside: amount
        case .putBack: -amount
        case .purchase(_, let fromSetAside): -fromSetAside
        case .income, .expense, .correction, .loanOut, .loanIn: .zero
        }
    }
}

/// What was typed, when it was in another currency than the book's.
public struct Original: Codable, Hashable, Sendable {
    public let amount: Money
    public let currency: Currency

    public init(amount: Money, currency: Currency) {
        self.amount = amount
        self.currency = currency
    }
}

/// Everything a person fills in when money moves.
public struct Entry: Sendable {
    public var amount: Money
    public var reason: String
    public var photos: [Photo]
    public var day: LocalDay
    public var at: Date
    public var original: Original?

    public init(_ amount: Money, reason: String, photos: [Photo] = [], day: LocalDay, at: Date, original: Original? = nil) {
        self.amount = amount
        self.reason = reason
        self.photos = photos
        self.day = day
        self.at = at
        self.original = original
    }
}
