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

    public let first: LocalDay
    public let balance: [Point]
    public let months: [Month]
}

/// One month of spending, and who got the money.
public struct SpendingMonth: Identifiable, Equatable, Sendable {
    public struct Place: Equatable, Sendable {
        public let name: String
        public let amount: Money
        public let count: Int
        public let category: Category
    }

    public let first: LocalDay
    public let spending: Spending
    public let places: [Place]

    public var id: LocalDay { first }
}

extension Book {
    /// Every month since the first thing that was bought, oldest first. Empty months are in it too.
    public func spendingMonths(through today: LocalDay) -> [SpendingMonth] {
        let spent = moves.filter { move in
            switch move.kind {
            case .expense, .purchase: move.day <= today
            case .income, .setAside, .putBack, .correction, .loanOut, .loanIn, .borrowed, .repaid: false
            }
        }
        guard let oldest = spent.map(\.day).min() else { return [] }
        let byMonth = Dictionary(grouping: spent) { LocalDay(year: $0.day.year, month: $0.day.month, day: 1) }
        var months: [SpendingMonth] = [], month = LocalDay(year: oldest.year, month: oldest.month, day: 1)
        while month <= today {
            let moves = byMonth[month] ?? []
            months.append(SpendingMonth(first: month, spending: Spending(of: moves), places: places(moves)))
            month = month.adding(months: 1)
        }
        return months
    }

    private func places(_ moves: [Move]) -> [SpendingMonth.Place] {
        var found: [String: (name: String, amount: Money, count: Int, category: Category)] = [:]
        for move in moves {
            guard case .expense(let category) = move.kind else { continue }
            var place = found[move.reason.lowercased()] ?? (move.reason, .zero, 0, category)
            place.amount += move.amount
            place.count += 1
            place.category = category
            found[move.reason.lowercased()] = place
        }
        return found.values.sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }.prefix(5)
            .map { SpendingMonth.Place(name: $0.name, amount: $0.amount, count: $0.count, category: $0.category) }
    }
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

        return Trends(first: first, balance: balance(from: first, through: today), months: months)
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
}
