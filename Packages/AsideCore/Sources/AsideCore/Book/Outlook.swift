public struct Outlook: Equatable, Sendable {
    public let setAside: Money
    public let remaining: Money
    /// From 0 to 1.
    public let progress: Double
    /// Negative once the day has passed.
    public let daysLeft: Int?
    /// When the scheduled top-ups finish the plan. Nil if they never do.
    public let readyOn: LocalDay?
    /// What the scheduled top-ups will still leave unpaid on the day.
    public let missingOnDay: Money
}

extension Book {
    public func outlook(for plan: Plan, today: LocalDay) -> Outlook {
        let held = balances.setAside(for: plan.id)
        let remaining = max(plan.price - held, .zero)
        let days = topUpDays(for: plan.id)
        var left = remaining
        var leftOnDay = remaining
        var readyOn = remaining == .zero ? today : nil
        for (day, amount) in days where left > .zero {
            left = max(left - amount, .zero)
            if let due = plan.day, day <= due { leftOnDay = left }
            if left == .zero { readyOn = day }
        }
        return Outlook(
            setAside: held,
            remaining: remaining,
            progress: min(Double(held.minor) / Double(max(plan.price.minor, 1)), 1),
            daysLeft: plan.day.map { today.days(until: $0) },
            readyOn: readyOn,
            missingOnDay: plan.day == nil ? .zero : leftOnDay
        )
    }

    /// The even amount that pays off the rest by the plan's day, rounded up to a whole unit. Nil without a day or a run before it.
    public func suggestedTopUp(for plan: Plan, every cadence: Cadence, from start: LocalDay) -> Money? {
        let remaining = plan.price - balances.setAside(for: plan.id)
        guard let day = plan.day, remaining > .zero else { return nil }
        let runs = cadence.runs(from: start, through: day)
        guard runs > 0 else { return nil }
        let unit = currency.minorPerMajor
        let each = (remaining.minor + runs - 1) / runs
        return Money(minor: min((each + unit - 1) / unit * unit, remaining.minor))
    }

    private func topUpDays(for plan: Plan.ID) -> [(LocalDay, Money)] {
        let longestLook = 520
        let active = schedules.filter { $0.plan == plan && !$0.isPaused }
        let days = active.flatMap { schedule in
            (0..<longestLook).map { (schedule.cadence.day(schedule.runs + $0, from: schedule.start), schedule.amount) }
        }
        return days.sorted { $0.0 < $1.0 }
    }
}
