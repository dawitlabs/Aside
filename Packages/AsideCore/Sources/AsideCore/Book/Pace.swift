/// What can be spent each day until the salary comes, using only money that is already there.
public struct Pace: Equatable, Sendable {
    public let payday: LocalDay
    /// Days to get through, today included and payday not.
    public let days: Int
    public let free: Money
    public let bills: Money
    public let savings: Money
    public let owed: Money
    public let spentToday: Money
    public let perDay: Money

    public var available: Money { free - bills - savings - owed }
    /// Below zero once today's share is used up.
    public var leftToday: Money { perDay - spentToday }
    public var isShort: Bool { available < .zero }
}

public struct SplitPart: Identifiable, Equatable, Sendable {
    public let plan: Plan.ID
    public var amount: Money

    public var id: Plan.ID { plan }

    public init(plan: Plan.ID, amount: Money) {
        self.plan = plan
        self.amount = amount
    }
}

extension Book {
    /// Nil without a salary to count down to.
    public func pace(today: LocalDay) -> Pace? {
        guard let payday = salary?.nextDay, payday > today else { return nil }
        let coming = movesComing(before: payday)
        let spentToday = moves.filter { move in
            if case .expense = move.kind { move.day == today && move.schedule == nil } else { false }
        }.map(\.amount).total()
        let free = balances.free
        let bills = coming.filter { if case .expense = $0.kind { true } else { false } }.map(\.amount).total()
        let savings = coming.filter { if case .setAside = $0.kind { true } else { false } }.map(\.amount).total()
        let owed = openLoans(.borrowed).filter { $0.day.map { $0 < payday } ?? false }.map(left).total()
        let days = today.days(until: payday)
        let start = max(free - bills - savings - owed + spentToday, .zero)
        let unit = currency.minorPerMajor
        return Pace(
            payday: payday, days: days, free: free, bills: bills, savings: savings, owed: owed,
            spentToday: spentToday, perDay: Money(minor: start.minor / days / unit * unit)
        )
    }

    /// The salary that arrived in the last week, if there is one.
    public func recentSalary(today: LocalDay) -> Move? {
        guard let salary else { return nil }
        return moves.last { $0.schedule == salary.id && (0..<7).contains($0.day.days(until: today)) }
    }

    /// Plans with the nearest day come first. Never uses more than half of what is left after bills.
    public func suggestedSplit(today: LocalDay) -> [SplitPart] {
        guard let salary, let payday = salary.nextDay, let pace = pace(today: today) else { return [] }
        let monthsWithoutDay = 6
        let coming = movesComing(before: payday)
        let balances = balances
        var budget = max(pace.available.minor, 0) / 2
        let open = plans.filter(\.isOpen).sorted { ($0.day ?? .distantFuture, $0.createdOn) < ($1.day ?? .distantFuture, $1.createdOn) }
        return open.compactMap { plan in
            let remaining = plan.price - balances.setAside(for: plan.id)
            guard remaining > .zero else { return nil }
            let paydays = plan.day.map { day in
                1 + (0..<120).prefix { salary.cadence.day(salary.runs + $0, from: salary.start) <= day }.count
            } ?? monthsWithoutDay
            let regular = coming.filter { $0.plan == plan.id }.map(\.amount).total()
            let share = (remaining.minor + paydays - 1) / paydays
            let step = currency.notch(for: plan.price).minor
            let wanted = min((share + step - 1) / step * step, remaining.minor) - regular.minor
            let amount = wanted <= budget ? wanted : budget / step * step
            guard amount > 0 else { return nil }
            budget -= amount
            return SplitPart(plan: plan.id, amount: Money(minor: amount))
        }
    }

    private func movesComing(before payday: LocalDay) -> [Move] {
        var future = self
        return future.run(through: payday.adding(days: -1), at: .distantPast).compactMap { result in
            if case .moved(let move) = result { move } else { nil }
        }
    }
}
