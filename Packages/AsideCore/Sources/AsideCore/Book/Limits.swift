public struct LimitStatus: Equatable, Sendable {
    public let limit: Money
    public let spent: Money

    public var left: Money { limit - spent }
    public var isOver: Bool { spent > limit }
    /// Four fifths used.
    public var isNear: Bool { spent.minor * 10 >= limit.minor * 8 }
}

extension Book {
    /// How a category stands in the month that `day` is in.
    public func limitStatus(_ category: Category, in day: LocalDay) -> LimitStatus? {
        guard let limit = limits[category] else { return nil }
        let first = LocalDay(year: day.year, month: day.month, day: 1)
        let spending = spending(from: first, through: first.adding(months: 1).adding(days: -1))
        let spent = spending.shares.first { $0.group == .category(category) }?.amount ?? .zero
        return LimitStatus(limit: limit, spent: spent)
    }
}
