/// One month, looked back on.
public struct Recap: Equatable, Sendable {
    public let first: LocalDay
    public let spent: Money
    public let earned: Money
    /// Set aside minus put back.
    public let saved: Money
    public let biggest: Spending.Share?
    public let busiestDay: LocalDay?
    public let busiestDayTotal: Money
    public let daysWithoutSpending: Int
    public let bought: [Plan]
}

extension Book {
    /// Nil if nothing moved that month.
    public func recap(ofMonthWith day: LocalDay) -> Recap? {
        let first = LocalDay(year: day.year, month: day.month, day: 1)
        let last = first.adding(months: 1).adding(days: -1)
        let month = moves.filter { $0.day >= first && $0.day <= last }
        guard !month.isEmpty else { return nil }
        let spending = spending(from: first, through: last)
        let busiest = spending.byDay.max { ($0.value, $1.key) < ($1.value, $0.key) }
        var earned = Money.zero
        var saved = Money.zero
        for move in month {
            switch move.kind {
            case .income: earned += move.amount
            case .setAside: saved += move.amount
            case .putBack: saved -= move.amount
            case .expense, .purchase, .correction, .loanOut, .loanIn, .borrowed, .repaid: break
            }
        }
        let bought = plans.filter { if case .bought(let day) = $0.status { day >= first && day <= last } else { false } }
        return Recap(
            first: first, spent: spending.total, earned: earned, saved: saved, biggest: spending.shares.first,
            busiestDay: busiest?.key, busiestDayTotal: busiest?.value ?? .zero,
            daysWithoutSpending: last.day - spending.byDay.count, bought: bought
        )
    }
}
