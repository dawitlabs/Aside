import Foundation

public struct Notice: Equatable, Sendable {
    public let id: String
    public let title: String
    public let body: String
    public let plan: Plan.ID?
    /// Nil means show it now.
    public let at: Date?
}

public struct NoticeSettings: Codable, Equatable, Sendable {
    public var isOn = true
    public var hour = 9
    public var minute = 0

    public init() {}
}

/// Works out future notifications by playing the schedules forward. Only this phone changes the book, so the amounts
/// stay right as long as the plan is made again after every change.
public struct NoticePlanner: Sendable {
    public let format: MoneyFormat
    public let settings: NoticeSettings
    public let calendar: Calendar

    /// iOS keeps 64 waiting notifications for an app and silently drops the rest.
    private static let most = 60
    private static let daysAhead = 90

    public init(format: MoneyFormat, settings: NoticeSettings, calendar: Calendar) {
        self.format = format
        self.settings = settings
        self.calendar = calendar
    }

    public func now(_ move: Move, in book: Book) -> Notice? {
        guard settings.isOn else { return nil }
        return notice(for: move, plan: move.plan.flatMap(book.plan), free: book.balances.free, at: nil)
    }

    /// For moves made as the app opens. Days whose notification time has passed were already announced.
    public func now(_ results: [Book.RunResult], in book: Book, at date: Date) -> [Notice] {
        guard settings.isOn else { return [] }
        let free = book.balances.free
        return results.filter { time(on: $0.day) > date }.compactMap { notice(for: $0, in: book, free: free, at: nil) }
    }

    public func upcoming(_ book: Book, after now: Date) -> [Notice] {
        guard settings.isOn else { return [] }
        var future = book
        var notices: [Notice] = []
        var day = LocalDay(now, in: calendar)
        let last = day.adding(days: Self.daysAhead)
        while day <= last, notices.count < Self.most {
            let at = time(on: day)
            for result in future.run(through: day, at: now) where at > now {
                let made = notice(for: result, in: future, free: future.balances.free, at: at)
                if let made { notices.append(made) }
            }
            if at > now { notices += reminders(on: day, in: future, at: at) + loanReminders(on: day, in: future, at: at) + recap(on: day, in: future, at: at) }
            day = day.adding(days: 1)
        }
        return Array(notices.prefix(Self.most))
    }

    private func reminders(on day: LocalDay, in book: Book, at: Date) -> [Notice] {
        let balances = book.balances
        return book.plans.filter(\.isOpen).compactMap { plan in
            let held = balances.setAside(for: plan.id)
            let isBuyingSoon = plan.day.map { day.days(until: $0) <= 1 } ?? false
            if day == plan.askAgainOn, !isBuyingSoon {
                return Notice(id: "ask-\(plan.id)", title: "Still want \(plan.name)?", body: "You said: \(plan.reason)", plan: plan.id, at: at)
            }
            guard let due = plan.day else { return nil }
            let isReady = held >= plan.price
            let amounts = "\(format.string(held)) of \(format.string(plan.price)) is set aside."
            switch day.days(until: due) {
            case 1:
                let body = isReady ? "\(format.string(held)) is ready." : amounts
                return Notice(id: "eve-\(plan.id)", title: "\(plan.name) is tomorrow", body: body, plan: plan.id, at: at)
            case 0:
                let body = (isReady ? "\(format.string(held)) is ready." : amounts) + " Buy it, or put the money back."
                return Notice(id: "day-\(plan.id)", title: "\(plan.name) is today", body: body, plan: plan.id, at: at)
            default:
                return nil
            }
        }
    }

    private func loanReminders(on day: LocalDay, in book: Book, at: Date) -> [Notice] {
        book.loans.filter { $0.day == day && book.left(of: $0) > .zero }.map { loan in
            let left = format.string(book.left(of: loan))
            let title = loan.direction == .lent ? "\(loan.person) owes you \(left)" : "You owe \(loan.person) \(left)"
            return Notice(id: "loan-\(loan.id)", title: title, body: "It should be paid back today.", plan: nil, at: at)
        }
    }

    private func recap(on day: LocalDay, in book: Book, at: Date) -> [Notice] {
        guard day.day == 1, let recap = book.recap(ofMonthWith: day.adding(days: -1)), recap.spent > .zero else { return [] }
        let title = "Last month in Aside"
        return [Notice(id: "recap-\(recap.first.year)-\(recap.first.month)", title: title, body: "See what you spent, set aside and bought.", plan: nil, at: at)]
    }

    /// Speaks up only when this expense crosses a line, so later ones do not repeat it.
    public func limitCrossed(by move: Move, in book: Book, named name: String) -> Notice? {
        guard settings.isOn, case .expense(let category) = move.kind, let after = book.limitStatus(category, in: move.day) else { return nil }
        let before = LimitStatus(limit: after.limit, spent: after.spent - move.amount)
        let id = "limit-\(category.rawValue)"
        if after.isOver, !before.isOver {
            return Notice(id: id, title: "Over your limit for \(name)", body: "\(format.string(after.spent)) of \(format.string(after.limit)) spent this month.", plan: nil, at: nil)
        }
        if after.isNear, !before.isNear {
            return Notice(id: id, title: "Close to your limit for \(name)", body: "\(format.string(after.left)) left this month.", plan: nil, at: nil)
        }
        return nil
    }

    public func shared(_ moves: [Move], in book: Book) -> Notice? {
        guard settings.isOn, let first = moves.first else { return nil }
        guard moves.count > 1 else { return now(first, in: book) }
        let total = format.string(moves.map(\.amount).total())
        return Notice(
            id: "share-\(first.id)", title: "\(total) left your balance",
            body: "Set aside for \(moves.count) things. \(format.string(book.balances.free)) is free.", plan: nil, at: nil
        )
    }

    private func notice(for result: Book.RunResult, in book: Book, free: Money, at: Date?) -> Notice? {
        switch result {
        case .moved(let move):
            return notice(for: move, plan: move.plan.flatMap(book.plan), free: free, at: at)
        case .short(let id, let needed, let free, let day):
            guard let plan = book.plan(id) else { return nil }
            return Notice(
                id: "short-\(id)-\(day.year)-\(day.month)-\(day.day)",
                title: "Nothing moved to \(plan.name)",
                body: "\(format.string(needed)) was due, but only \(format.string(free)) is free.",
                plan: id, at: at
            )
        }
    }

    private func notice(for move: Move, plan: Plan?, free: Money, at: Date?) -> Notice? {
        let amount = format.string(move.amount)
        let left = "\(format.string(free)) is free."
        let title: String
        let body: String
        switch move.kind {
        case .setAside:
            guard let plan else { return nil }
            title = "\(amount) left your balance"
            body = "Set aside for \(plan.name). \(left)"
        case .putBack:
            guard let plan else { return nil }
            title = "\(amount) is back in your balance"
            body = "From \(plan.name). \(left)"
        case .purchase:
            guard let plan else { return nil }
            title = "You bought \(plan.name)"
            body = "\(amount) paid. \(left)"
        case .income:
            title = "\(amount) came in"
            body = "\(move.reason). \(left)"
        case .expense:
            title = "\(amount) left your balance"
            body = "\(move.reason). \(left)"
        case .correction, .loanOut, .loanIn, .borrowed, .repaid:
            return nil
        }
        return Notice(id: "move-\(move.id)", title: title, body: body, plan: move.plan, at: at)
    }

    private func time(on day: LocalDay) -> Date {
        day.date(hour: settings.hour, minute: settings.minute, in: calendar)
    }
}
