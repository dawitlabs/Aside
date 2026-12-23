/// How money moved over a longer time, for drawing.
public struct Trends: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public let day: LocalDay
        /// Everything there was at the end of that day, set aside or not.
        public let total: Money
    }

    public struct Month: Equatable, Sendable {
        public let first: LocalDay
        public let earned: Money
        public let spent: Money
    }

    public struct Place: Equatable, Sendable {
        public let name: String
        public let amount: Money
        public let count: Int
    }

    public let first: LocalDay
    public let balance: [Point]
    public let months: [Month]
    public let spending: Spending
    /// Average for each day of the week, Monday first.
    public let weekdays: [Money]
    public let places: [Place]
}

extension Book {
    /// The last `count` months, this one included, or everything there is. Nil if nothing moved yet.
    public func trends(months count: Int?, through today: LocalDay) -> Trends? {
        guard let oldest = moves.map(\.day).min(), oldest <= today else { return nil }
        let thisMonth = LocalDay(year: today.year, month: today.month, day: 1)
        let first = count.map { max(oldest, thisMonth.adding(months: 1 - $0)) } ?? oldest
        let past = moves.filter { $0.day >= first && $0.day <= today }
        let spending = spending(from: first, through: today)

        var earned: [LocalDay: Money] = [:], spent: [LocalDay: Money] = [:]
        for move in past { if case .income = move.kind { earned[LocalDay(year: move.day.year, month: move.day.month, day: 1), default: .zero] += move.amount } }
        for (day, amount) in spending.byDay { spent[LocalDay(year: day.year, month: day.month, day: 1), default: .zero] += amount }
        var months: [Trends.Month] = [], month = LocalDay(year: first.year, month: first.month, day: 1)
        while month <= thisMonth {
            months.append(Trends.Month(first: month, earned: earned[month] ?? .zero, spent: spent[month] ?? .zero))
            month = month.adding(months: 1)
        }

        return Trends(
            first: first, balance: balance(from: first, through: today), months: months, spending: spending,
            weekdays: weekdays(spending, from: first, through: today), places: places(past)
        )
    }

    private func balance(from first: LocalDay, through today: LocalDay) -> [Trends.Point] {
        var changes: [LocalDay: Money] = [:], total = Money.zero
        for move in moves where move.day <= today {
            let change = move.changeInFree + move.changeInSetAside
            if move.day < first { total += change } else { changes[move.day, default: .zero] += change }
        }
        let length = first.days(until: today)
        // More points than the screen can show only make it slower.
        let step = max(length / 120, 1)
        var points: [Trends.Point] = [], next = changes.keys.sorted()[...]
        for end in Array(stride(from: length, through: 0, by: -step)).reversed() {
            let day = first.adding(days: end)
            while let change = next.first, change <= day { total += changes[next.removeFirst()] ?? .zero }
            points.append(Trends.Point(day: day, total: total))
        }
        return points
    }

    private func weekdays(_ spending: Spending, from first: LocalDay, through today: LocalDay) -> [Money] {
        let monday = LocalDay(year: 2024, month: 1, day: 1)
        func place(_ day: LocalDay) -> Int { ((monday.days(until: day) % 7) + 7) % 7 }
        var totals = [Money](repeating: .zero, count: 7)
        for (day, amount) in spending.byDay { totals[place(day)] += amount }
        let length = first.days(until: today) + 1, start = place(first)
        return totals.enumerated().map { index, total in
            let offset = (index - start + 7) % 7
            let count = offset < length ? (length - offset - 1) / 7 + 1 : 0
            return count == 0 ? .zero : Money(minor: total.minor / count)
        }
    }

    private func places(_ moves: [Move]) -> [Trends.Place] {
        var found: [String: (name: String, amount: Money, count: Int)] = [:]
        for move in moves {
            guard case .expense = move.kind else { continue }
            var place = found[move.reason.lowercased()] ?? (move.reason, .zero, 0)
            place.amount += move.amount
            place.count += 1
            found[move.reason.lowercased()] = place
        }
        return found.values.sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }.prefix(5).map { Trends.Place(name: $0.name, amount: $0.amount, count: $0.count) }
    }
}
