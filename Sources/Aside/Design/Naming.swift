import AsideCore
import Foundation

extension AsideCore.Category {
    var name: String {
        switch self {
        case .groceries: "Groceries"
        case .eatingOut: "Eating out"
        case .transport: "Transport"
        case .home: "Home"
        case .bills: "Bills"
        case .health: "Health"
        case .fun: "Fun"
        case .clothes: "Clothes"
        case .gifts: "Gifts"
        case .other: "Other"
        }
    }
}

extension Spending.Group {
    var name: String {
        switch self {
        case .category(let category): category.name
        case .plans: "Things you planned"
        }
    }
}

extension LocalDay {
    var noon: Date { date(in: .current) }

    func name(from today: LocalDay) -> String {
        switch today.days(until: self) {
        case 0: "Today"
        case 1: "Tomorrow"
        case -1: "Yesterday"
        // The year only helps when the day is far away.
        default: abs(today.days(until: self)) < 180 ? noon.formatted(.dateTime.day().month(.wide)) : noon.formatted(.dateTime.day().month(.wide).year())
        }
    }

    func countdown(from today: LocalDay) -> String {
        let days = today.days(until: self)
        return switch days {
        case 0: "Today"
        case 1: "Tomorrow"
        case ..<0: "Was \(noon.formatted(.dateTime.day().month()))"
        default: "\(days) days"
        }
    }
}

extension Schedule {
    var rhythm: String {
        switch cadence {
        case .weekly: "Every \(start.noon.formatted(.dateTime.weekday(.wide)))"
        case .everyTwoWeeks: "Every other \(start.noon.formatted(.dateTime.weekday(.wide)))"
        case .monthly: "Every month"
        }
    }
}

extension BookProblem {
    func message(_ format: MoneyFormat) -> String {
        switch self {
        case .amountMissing: "Type an amount first."
        case .nameMissing: "Say what it is."
        case .reasonMissing: "Say why."
        case .notEnoughFree(let free): "Only \(format.string(free)) is free."
        case .moreThanNeeded(let needed): "It only needs \(format.string(needed)) more."
        case .moreThanSetAside(let held): "Only \(format.string(held)) is set aside."
        case .currencyInUse: "This currency counts cents differently, so your amounts can’t move to it."
        case .moreThanOwed(let left): "Only \(format.string(left)) is still open."
        case .loanMissing, .planMissing, .planClosed, .moveMissing, .moveIsFixed, .scheduleMissing: "That has already changed."
        }
    }
}
