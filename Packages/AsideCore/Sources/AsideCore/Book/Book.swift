import Foundation

public enum BookProblem: Error, Equatable, Sendable {
    case amountMissing, nameMissing, reasonMissing
    case planMissing, planClosed
    case notEnoughFree(Money)
    case moreThanNeeded(Money)
    case moreThanSetAside(Money)
    case moveMissing, moveIsFixed
    case scheduleMissing
    case loanMissing
    case moreThanOwed(Money)
    case currencyInUse
}

public struct Balances: Equatable, Sendable {
    public private(set) var free = Money.zero
    private var byPlan: [Plan.ID: Money] = [:]

    public func setAside(for plan: Plan.ID) -> Money { byPlan[plan] ?? .zero }
    public var setAside: Money { byPlan.values.total() }
    public var total: Money { free + setAside }

    mutating func apply(_ move: Move) {
        free += move.changeInFree
        if let plan = move.plan { byPlan[plan, default: .zero] += move.changeInSetAside }
    }
}

/// Every balance is worked out from the moves, so what the app shows can never disagree with its own history.
public struct Book: Codable, Equatable, Sendable {
    public private(set) var currency: Currency
    public private(set) var moves: [Move] = []
    public private(set) var plans: [Plan] = []
    public private(set) var schedules: [Schedule] = []
    private var salaryID: Schedule.ID?
    // Optional, because books saved by the first version have neither.
    private var savedLoans: [Loan]?
    private var savedLimits: [Category: Money]?

    public init(currency: Currency) { self.currency = currency }

    public var balances: Balances {
        var balances = Balances()
        for move in moves { balances.apply(move) }
        return balances
    }

    public var loans: [Loan] { savedLoans ?? [] }
    public var limits: [Category: Money] { savedLimits ?? [:] }

    public func loan(_ id: Loan.ID) -> Loan? { loans.first { $0.id == id } }

    public func plan(_ id: Plan.ID) -> Plan? { plans.first { $0.id == id } }

    public func moves(of plan: Plan.ID) -> [Move] { moves.filter { $0.plan == plan } }

    public var photos: Set<Photo> {
        Set(plans.flatMap(\.photos)).union(moves.flatMap(\.photos))
    }

    public mutating func use(_ currency: Currency) throws(BookProblem) {
        let isEmpty = moves.isEmpty && plans.isEmpty && schedules.isEmpty
        guard isEmpty || currency.fractionDigits == self.currency.fractionDigits else { throw .currencyInUse }
        self.currency = currency
    }

    @discardableResult
    public mutating func earn(_ entry: Entry) throws(BookProblem) -> Move {
        record(.income, try checked(entry))
    }

    /// Can take the free balance below zero: the money is already spent, and refusing to log it would hide that.
    @discardableResult
    public mutating func spend(_ entry: Entry, on category: Category) throws(BookProblem) -> Move {
        record(.expense(category), try checked(entry))
    }

    @discardableResult
    public mutating func correctFree(to entry: Entry) throws(BookProblem) -> Move? {
        var change = entry
        change.amount = entry.amount - balances.free
        guard change.amount != .zero else { return nil }
        change.reason = try Self.filled(entry.reason, or: .reasonMissing)
        return record(.correction, change)
    }

    public mutating func change(_ id: Move.ID, to entry: Entry, category: Category? = nil) throws(BookProblem) {
        let index = try editableMove(id)
        let entry = try checked(entry)
        moves[index].amount = entry.amount
        moves[index].reason = entry.reason
        moves[index].photos = entry.photos
        moves[index].day = entry.day
        moves[index].original = entry.original
        if let category, case .expense = moves[index].kind { moves[index].kind = .expense(category) }
    }

    public mutating func remove(_ id: Move.ID) throws(BookProblem) {
        moves.remove(at: try editableMove(id))
    }

    public mutating func add(_ plan: Plan) throws(BookProblem) {
        plans.append(try checked(plan))
    }

    public mutating func change(_ plan: Plan) throws(BookProblem) {
        let index = try openPlan(plan.id)
        plans[index] = try checked(plan)
    }

    @discardableResult
    public mutating func setAside(_ entry: Entry, for id: Plan.ID) throws(BookProblem) -> Move {
        let plan = plans[try openPlan(id)]
        let entry = try checked(entry, otherwise: plan.reason)
        let balances = balances
        let needed = max(plan.price - balances.setAside(for: id), .zero)
        guard entry.amount <= needed else { throw .moreThanNeeded(needed) }
        guard entry.amount <= balances.free else { throw .notEnoughFree(max(balances.free, .zero)) }
        return record(.setAside(plan: id), entry)
    }

    @discardableResult
    public mutating func putBack(_ entry: Entry, from id: Plan.ID) throws(BookProblem) -> Move {
        let plan = plans[try openPlan(id)]
        let entry = try checked(entry, otherwise: plan.reason)
        let held = balances.setAside(for: id)
        guard entry.amount <= held else { throw .moreThanSetAside(held) }
        return record(.putBack(plan: id), entry)
    }

    /// Pays from what was set aside first, then from the free balance. Anything left over goes back.
    @discardableResult
    public mutating func buy(_ id: Plan.ID, paying entry: Entry) throws(BookProblem) -> Move {
        let index = try openPlan(id)
        var entry = try checked(entry, otherwise: plans[index].reason)
        let held = balances.setAside(for: id)
        let fromSetAside = min(held, entry.amount)
        let purchase = record(.purchase(plan: id, fromSetAside: fromSetAside), entry)
        entry.amount = held - fromSetAside
        entry.photos = []
        entry.original = nil
        if entry.amount > .zero { record(.putBack(plan: id), entry) }
        close(index, as: .bought(entry.day))
        return purchase
    }

    /// Drops the plan and returns all of its money.
    @discardableResult
    public mutating func letGo(_ id: Plan.ID, reason: String = "", day: LocalDay, at: Date) throws(BookProblem) -> Move? {
        let index = try openPlan(id)
        let held = balances.setAside(for: id)
        var move: Move?
        if held > .zero {
            let entry = try checked(Entry(held, reason: reason, day: day, at: at), otherwise: plans[index].reason)
            move = record(.putBack(plan: id), entry)
        }
        close(index, as: .letGo(day))
        return move
    }

    /// Sets aside for several plans at once, or for none if one of them is refused.
    @discardableResult
    public mutating func share(_ parts: [SplitPart], day: LocalDay, at: Date) throws(BookProblem) -> [Move] {
        var next = self
        var made: [Move] = []
        for part in parts where part.amount > .zero {
            made.append(try next.setAside(Entry(part.amount, reason: "", day: day, at: at), for: part.plan))
        }
        self = next
        return made
    }

    public mutating func keep(_ id: Plan.ID, on day: LocalDay) throws(BookProblem) {
        plans[try openPlan(id)].keptOn = day
    }

    public mutating func setLimit(_ limit: Money?, for category: Category) {
        var next = limits
        next[category] = limit.flatMap { $0 > .zero ? $0 : nil }
        savedLimits = next
    }

    @discardableResult
    public mutating func add(_ loan: Loan, of entry: Entry) throws(BookProblem) -> Move {
        let person = try Self.filled(loan.person, or: .nameMissing)
        let entry = try checked(entry, otherwise: loan.reason.isEmpty ? person : loan.reason)
        savedLoans = loans + [Loan(id: loan.id, direction: loan.direction, person: person, reason: loan.reason, day: loan.day, createdOn: loan.createdOn)]
        return record(loan.direction == .lent ? .loanOut(loan.id) : .borrowed(loan.id), entry)
    }

    @discardableResult
    public mutating func payBack(_ entry: Entry, for id: Loan.ID) throws(BookProblem) -> Move {
        guard let loan = loan(id) else { throw .loanMissing }
        let entry = try checked(entry, otherwise: loan.reason.isEmpty ? loan.person : loan.reason)
        let left = left(of: loan)
        guard entry.amount <= left else { throw .moreThanOwed(left) }
        return record(loan.direction == .lent ? .loanIn(id) : .repaid(id), entry)
    }

    /// Until version 3, borrowed money was added to the balance. A correction made after that already
    /// brought the balance in line, so it takes over the difference and the corrected balance stays true.
    mutating func takeBorrowedMoneyOut() {
        let borrowed = Set(loans.filter { $0.direction == .borrowed }.map(\.id))
        for index in moves.indices {
            guard let loan = moves[index].loan, borrowed.contains(loan) else { continue }
            let change = moves[index].changeInFree
            switch moves[index].kind {
            case .loanIn: moves[index].kind = .borrowed(loan)
            case .loanOut: moves[index].kind = .repaid(loan)
            default: continue
            }
            if let later = moves[index...].firstIndex(where: { $0.kind == .correction }) { moves[later].amount += change }
        }
    }

    /// Closes a loan that will not be paid back. The balance stays as it is.
    public mutating func forgive(_ id: Loan.ID) throws(BookProblem) {
        var next = loans
        guard let index = next.firstIndex(where: { $0.id == id }) else { throw .loanMissing }
        next[index].isForgiven = true
        savedLoans = next
    }

    /// Takes a loan out as if it never happened.
    public mutating func removeLoan(_ id: Loan.ID) throws(BookProblem) {
        guard loan(id) != nil else { throw .loanMissing }
        savedLoans = loans.filter { $0.id != id }
        moves.removeAll { $0.loan == id }
    }

    public mutating func add(_ schedule: Schedule) throws(BookProblem) {
        guard schedule.amount > .zero else { throw .amountMissing }
        if let plan = schedule.plan {
            _ = try openPlan(plan)
        } else {
            _ = try Self.filled(schedule.reason, or: .reasonMissing)
        }
        schedules.append(schedule)
    }

    public mutating func removeSchedule(_ id: Schedule.ID) throws(BookProblem) {
        schedules.remove(at: try schedule(id))
        if id == salaryID { salaryID = nil }
    }

    public var salary: Schedule? { schedules.first { $0.id == salaryID } }

    /// Replaces the salary. It first arrives after `today`, because today's money is already in the balance.
    public mutating func setSalary(_ amount: Money, reason: String, dayOfMonth: Int, after today: LocalDay) throws(BookProblem) {
        // January has 31 days, so counting from it keeps a salary on the 31st from sticking to a shorter month's last day.
        let start = LocalDay(year: today.year, month: 1, day: min(max(dayOfMonth, 1), 31))
        var salary = Schedule(kind: .income, amount: amount, reason: reason, cadence: .monthly, start: start)
        salary.skip(to: today.adding(days: 1))
        let old = salaryID
        try add(salary)
        schedules.removeAll { $0.id == old }
        salaryID = salary.id
    }

    /// The bank says the salary has arrived. It takes the place of this month's scheduled one, before or after its day.
    public mutating func receiveSalary(_ entry: Entry) throws(BookProblem) -> Move {
        let entry = try checked(entry)
        guard let salary, let index = schedules.firstIndex(where: { $0.id == salary.id }) else { return record(.income, entry) }
        let nearby = 7
        if let logged = moves.lastIndex(where: { $0.schedule == salary.id && abs($0.day.days(until: entry.day)) <= nearby }) {
            moves[logged].amount = entry.amount
            return moves[logged]
        }
        guard let next = salary.nextDay, (0...nearby).contains(entry.day.days(until: next)) else { return record(.income, entry) }
        schedules[index].runs += 1
        return record(.income, entry, by: salary.id)
    }

    /// Moves the first balance back to an earlier day, so that everything that happened since still leads to the same money.
    mutating func openEarlier(on day: LocalDay, before change: Money, at now: Date) {
        if moves.first?.kind == .correction {
            moves[0].amount -= change
            moves[0].day = min(moves[0].day, day)
        } else {
            moves.insert(Move(id: UUID(), kind: .correction, amount: .zero - change, reason: "What I had at the start", photos: [], day: day, loggedAt: now, schedule: nil, original: nil), at: 0)
        }
    }

    public mutating func pause(_ id: Schedule.ID) throws(BookProblem) {
        schedules[try schedule(id)].isPaused = true
    }

    /// Carries on from `day`. Whatever fell due during the pause is not caught up.
    public mutating func resume(_ id: Schedule.ID, from day: LocalDay) throws(BookProblem) {
        let index = try schedule(id)
        schedules[index].isPaused = false
        schedules[index].skip(to: day)
    }

    public enum RunResult: Equatable, Sendable {
        case moved(Move)
        /// The free balance could not cover a top-up, so nothing moved.
        case short(plan: Plan.ID, needed: Money, free: Money, day: LocalDay)

        public var day: LocalDay {
            switch self {
            case .moved(let move): move.day
            case .short(_, _, _, let day): day
            }
        }
    }

    /// Carries out everything due up to and including `day`, in date order.
    public mutating func run(through day: LocalDay, at now: Date) -> [RunResult] {
        var results: [RunResult] = []
        var running = balances
        while let due = nextDue(through: day) {
            let schedule = schedules[due.index]
            schedules[due.index].runs += 1
            var amount = schedule.amount
            var reason = schedule.reason
            let kind: Move.Kind
            switch schedule.kind {
            case .income: kind = .income
            case .expense(let category): kind = .expense(category)
            case .topUp(let id):
                guard let plan = plan(id), plan.isOpen else { continue }
                amount = min(amount, plan.price - running.setAside(for: id))
                guard amount > .zero else { continue }
                guard amount <= running.free else {
                    results.append(.short(plan: id, needed: amount, free: max(running.free, .zero), day: due.day))
                    continue
                }
                kind = .setAside(plan: id)
                if reason.isEmpty { reason = plan.reason }
            }
            let move = record(kind, Entry(amount, reason: reason, day: due.day, at: now), by: schedule.id)
            running.apply(move)
            results.append(.moved(move))
        }
        return results
    }

    private func nextDue(through day: LocalDay) -> (index: Int, day: LocalDay)? {
        var best: (index: Int, day: LocalDay)?
        for (index, schedule) in schedules.enumerated() {
            guard let next = schedule.nextDay, next <= day else { continue }
            guard let current = best else { best = (index, next); continue }
            let isSooner = (next, schedule.turn) < (current.day, schedules[current.index].turn)
            if isSooner { best = (index, next) }
        }
        return best
    }

    @discardableResult
    private mutating func record(_ kind: Move.Kind, _ entry: Entry, by schedule: Schedule.ID? = nil) -> Move {
        let move = Move(
            id: UUID(), kind: kind, amount: entry.amount, reason: entry.reason,
            photos: entry.photos, day: entry.day, loggedAt: entry.at, schedule: schedule, original: entry.original
        )
        moves.append(move)
        return move
    }

    private mutating func close(_ index: Int, as status: Plan.Status) {
        let id = plans[index].id
        plans[index].status = status
        schedules.removeAll { $0.plan == id }
    }

    private func openPlan(_ id: Plan.ID) throws(BookProblem) -> Int {
        guard let index = plans.firstIndex(where: { $0.id == id }) else { throw .planMissing }
        guard plans[index].isOpen else { throw .planClosed }
        return index
    }

    private func editableMove(_ id: Move.ID) throws(BookProblem) -> Int {
        guard let index = moves.firstIndex(where: { $0.id == id }) else { throw .moveMissing }
        switch moves[index].kind {
        case .income, .expense: return index
        case .correction, .setAside, .putBack, .purchase, .loanOut, .loanIn, .borrowed, .repaid: throw .moveIsFixed
        }
    }

    private func schedule(_ id: Schedule.ID) throws(BookProblem) -> Int {
        guard let index = schedules.firstIndex(where: { $0.id == id }) else { throw .scheduleMissing }
        return index
    }

    private func checked(_ entry: Entry, otherwise reason: String = "") throws(BookProblem) -> Entry {
        guard entry.amount > .zero else { throw .amountMissing }
        var entry = entry
        let typed = entry.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.reason = try Self.filled(typed.isEmpty ? reason : typed, or: .reasonMissing)
        return entry
    }

    private func checked(_ plan: Plan) throws(BookProblem) -> Plan {
        var plan = plan
        plan.name = try Self.filled(plan.name, or: .nameMissing)
        guard plan.price > .zero else { throw .amountMissing }
        plan.reason = try Self.filled(plan.reason, or: .reasonMissing)
        return plan
    }

    private static func filled(_ text: String, or problem: BookProblem) throws(BookProblem) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw problem }
        return trimmed
    }
}
