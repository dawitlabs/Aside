/// What was spent up to each day of this month, next to the month before.
public struct MonthLine: Equatable, Sendable {
    public let first: LocalDay
    /// One total for each day up to today.
    public let now: [Money]
    /// One total for each day of the month before.
    public let before: [Money]

    public var spent: Money { now.last ?? .zero }

    /// A shorter month stays at its total after its last day.
    public func before(onDay day: Int) -> Money { before[min(max(day, 1), before.count) - 1] }
}

extension Book {
    public func monthLine(today: LocalDay) -> MonthLine {
        let first = LocalDay(year: today.year, month: today.month, day: 1), earlier = first.adding(months: -1)
        return MonthLine(first: first, now: running(from: first, through: today), before: running(from: earlier, through: first.adding(days: -1)))
    }

    private func running(from first: LocalDay, through last: LocalDay) -> [Money] {
        let days = spending(from: first, through: last).byDay
        var total = Money.zero
        return (first.day...last.day).map { day in
            total += days[LocalDay(year: first.year, month: first.month, day: day)] ?? .zero
            return total
        }
    }

    /// The newest moves, without the ones that only bring the balance in line.
    public func latest(_ count: Int, through today: LocalDay) -> [Move] {
        let real = moves.filter { $0.kind != .correction && $0.day <= today }
        return Array(real.sorted { ($0.day, $0.loggedAt) > ($1.day, $1.loggedAt) }.prefix(count))
    }
}
