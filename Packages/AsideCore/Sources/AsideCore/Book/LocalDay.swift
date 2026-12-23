import Foundation

public struct LocalDay: Codable, Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    static let distantFuture = LocalDay(year: 9999, month: 12, day: 31)

    public init(_ date: Date, in calendar: Calendar) {
        let parts = Self.gregorian(calendar.timeZone).dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    public func adding(days: Int) -> LocalDay { moved(.day, by: days) }

    /// Keeps to the last day of a shorter month: 31 January plus one month is 28 or 29 February.
    public func adding(months: Int) -> LocalDay { moved(.month, by: months) }

    /// The next time this day of the month comes round, today included. Shorter months use their last day.
    public func next(dayOfMonth: Int) -> LocalDay {
        let first = LocalDay(year: year, month: month, day: 1)
        let match = { (month: LocalDay) in
            let last = month.adding(months: 1).adding(days: -1)
            return LocalDay(year: month.year, month: month.month, day: min(max(dayOfMonth, 1), last.day))
        }
        let here = match(first)
        return here >= self ? here : match(first.adding(months: 1))
    }

    public func days(until other: LocalDay) -> Int {
        Self.gregorian(.gmt).dateComponents([.day], from: noon(.gmt), to: other.noon(.gmt)).day ?? 0
    }

    public func date(hour: Int = 12, minute: Int = 0, in calendar: Calendar) -> Date {
        let calendar = Self.gregorian(calendar.timeZone)
        let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return calendar.date(from: parts) ?? .distantPast
    }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    private func moved(_ part: Calendar.Component, by count: Int) -> LocalDay {
        let calendar = Self.gregorian(.gmt)
        guard let date = calendar.date(byAdding: part, value: count, to: noon(.gmt)) else { return self }
        return LocalDay(date, in: calendar)
    }

    private func noon(_ timeZone: TimeZone) -> Date { date(in: Self.gregorian(timeZone)) }

    private static func gregorian(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
