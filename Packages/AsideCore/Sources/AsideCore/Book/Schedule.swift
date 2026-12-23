import Foundation

public enum Cadence: String, Codable, CaseIterable, Hashable, Sendable {
    case weekly, everyTwoWeeks, monthly

    /// Counted from the first day every time, so a schedule on the 31st returns to the 31st after a short month.
    func day(_ index: Int, from start: LocalDay) -> LocalDay {
        switch self {
        case .weekly: start.adding(days: 7 * index)
        case .everyTwoWeeks: start.adding(days: 14 * index)
        case .monthly: start.adding(months: index)
        }
    }

    func runs(from start: LocalDay, through end: LocalDay) -> Int {
        var count = 0
        while day(count, from: start) <= end { count += 1 }
        return count
    }
}

public struct Schedule: Identifiable, Codable, Hashable, Sendable {
    public enum Kind: Codable, Hashable, Sendable {
        case income
        case expense(Category)
        case topUp(plan: Plan.ID)
    }

    public let id: UUID
    public let kind: Kind
    public let amount: Money
    public let reason: String
    public let cadence: Cadence
    public let start: LocalDay
    public internal(set) var isPaused = false
    var runs = 0

    public init(id: UUID = UUID(), kind: Kind, amount: Money, reason: String, cadence: Cadence, start: LocalDay) {
        self.id = id
        self.kind = kind
        self.amount = amount
        self.reason = reason
        self.cadence = cadence
        self.start = start
    }

    public var nextDay: LocalDay? { isPaused ? nil : cadence.day(runs, from: start) }

    public var plan: Plan.ID? {
        if case .topUp(let plan) = kind { plan } else { nil }
    }

    /// On a shared day money comes in before it goes out, and plans wait until bills are paid.
    var turn: Int {
        switch kind {
        case .income: 0
        case .expense: 1
        case .topUp: 2
        }
    }

    mutating func skip(to day: LocalDay) {
        while cadence.day(runs, from: start) < day { runs += 1 }
    }
}
