import Foundation

public struct BankAccount: Identifiable, Codable, Equatable, Sendable {
    let bank: String
    var digits: String?
    public internal(set) var balance: Money
    public internal(set) var day: LocalDay

    public var id: String { Self.name(bank, digits) }

    static func name(_ bank: String, _ digits: String?) -> String { digits.map { "\(bank) \($0)" } ?? bank }
}

/// What is known from bank messages.
public struct BankLog: Codable, Equatable, Sendable {
    struct Logged: Codable, Equatable, Sendable {
        let move: Move.ID
        var account: String
        let direction: BankMessage.Direction
        let plain: Money
        let day: LocalDay
        let mentions: [String]
        /// False for an entry that was typed by hand, which Aside must not remove.
        let isOurs: Bool
    }

    public internal(set) var accounts: [BankAccount] = []
    var seen: [String] = []
    var logged: [Logged] = []

    public var total: Money { accounts.map(\.balance).total() }
}

extension AppState {
    public var banks: BankLog { bankLog ?? BankLog() }

    /// Logs every message that moved money, without asking. Returns the moves it made.
    @discardableResult
    public mutating func take(_ messages: [IncomingMessage], today: LocalDay, at now: Date) -> [Move] {
        var log = banks
        var made: [Move] = []
        for incoming in messages {
            let mark = Self.mark(incoming.text)
            guard !log.seen.contains(mark) else { continue }
            log.seen.append(mark)
            switch BankReader.read(incoming.text, today: today) {
            case .nothing: break
            case .balanceOnly(var message):
                message.day = message.day ?? incoming.day
                log.settleAccount(of: &message)
                log.note(message, on: today)
            case .moved(var message):
                message.day = message.day ?? incoming.day
                log.settleAccount(of: &message)
                let isRepeat = log.isRepeat(message)
                log.settleAmount(of: &message)
                log.note(message, on: today)
                if !isRepeat, let move = file(message, in: &log, today: today, at: now) { made.append(move) }
            }
        }
        log.seen = log.seen.suffix(600)
        log.logged = log.logged.suffix(200)
        bankLog = log
        return made
    }

    /// Makes the free balance agree with the banks. Money that is set aside stays set aside.
    public mutating func matchBanks(reason: String, today: LocalDay, at now: Date) throws(BookProblem) {
        let free = banks.total - book.balances.setAside
        try book.correctFree(to: Entry(free, reason: reason, day: today, at: now))
    }

    /// The newest entries that came from messages.
    public var bankMoves: [Move] {
        let ids = Set(banks.logged.map(\.move))
        return book.moves.reversed().filter { ids.contains($0.id) }
    }

    public mutating func forgetAccount(_ id: BankAccount.ID) { bankLog?.accounts.removeAll { $0.id == id } }

    private mutating func file(_ message: BankMessage, in log: inout BankLog, today: LocalDay, at now: Date) -> Move? {
        let day = message.day ?? today
        // Money that moved before the first entry is already in the balance the owner typed.
        if let first = book.moves.first, day < first.day { return nil }
        if let known = alreadyLogged(message, on: day, in: log) {
            log.remember(known, from: message, on: day, isOurs: false)
            return nil
        }
        if let half = log.logged.lastIndex(where: { isOwnTransfer($0, message, on: day) }) {
            return cancel(log.logged.remove(at: half), with: message, on: day, at: now)
        }
        let entry = Entry(message.amount, reason: message.reason, day: day, at: now)
        let move: Move?
        if message.direction == .moneyIn {
            move = message.isSalary ? (try? book.receiveSalary(entry)) : (try? book.earn(entry))
        } else {
            move = try? book.spend(entry, on: suggestedCategory(for: message))
        }
        if let move { log.remember(move, from: message, on: day, isOurs: true) }
        return move
    }

    /// The same amount left one account and reached another, and one of the messages names the other account.
    private func isOwnTransfer(_ half: BankLog.Logged, _ message: BankMessage, on day: LocalDay) -> Bool {
        guard half.isOurs, half.direction != message.direction, half.plain == message.plain, half.account != message.account, abs(half.day.days(until: day)) <= 1 else { return false }
        let names = half.account.split(separator: " ").map(String.init), others = message.account.split(separator: " ").map(String.init)
        let isSameBank = names.first == others.first
        func isNamed(_ account: [String], in mentions: [String]) -> Bool {
            isSameBank ? account.count > 1 && mentions.contains(account.last ?? "") : mentions.contains(account.first ?? "")
        }
        return isNamed(names, in: message.mentions) || isNamed(others, in: half.mentions)
    }

    /// Money that only changed accounts was neither spent nor earned. Its fee was.
    private mutating func cancel(_ half: BankLog.Logged, with message: BankMessage, on day: LocalDay, at now: Date) -> Move? {
        let sent = half.direction == .moneyOut ? book.moves.first { $0.id == half.move }?.amount ?? half.plain : message.amount
        try? book.remove(half.move)
        guard sent > half.plain else { return nil }
        return try? book.spend(Entry(sent - half.plain, reason: "Transfer fee", day: day, at: now), on: .bills)
    }

    /// Something typed by hand, bought from a plan or added by a schedule must not be counted twice.
    private func alreadyLogged(_ message: BankMessage, on day: LocalDay, in log: BankLog) -> Move? {
        let taken = Set(log.logged.map(\.move))
        return book.moves.last { move in
            guard !taken.contains(move.id), move.amount == message.amount || move.amount == message.plain else { return false }
            let isSameWay = switch move.kind {
            case .income, .loanIn: message.direction == .moneyIn
            case .expense, .purchase, .loanOut: message.direction == .moneyOut
            case .setAside, .putBack, .correction: false
            }
            return isSameWay && abs(move.day.days(until: day)) <= (move.schedule == nil ? 1 : 4)
        }
    }

    private func suggestedCategory(for message: BankMessage) -> Category {
        let reason = message.reason
        for move in book.moves.reversed() where move.reason == reason { if case .expense(let category) = move.kind { return category } }
        if message.isBill { return .bills }
        let words: [(Category, [String])] = [
            (.groceries, ["supermarket", "market", "grocery", "mart"]), (.eatingOut, ["restaurant", "cafe", "coffee", "burger", "pizza"]),
            (.transport, ["fuel", "ride", "taxi", "petrol", "transport"]), (.health, ["pharmacy", "hospital", "clinic"]),
        ]
        let name = reason.lowercased()
        return words.first { $0.1.contains { name.contains($0) } }?.0 ?? .other
    }

    /// The same on every launch, unlike Swift's own hash.
    private static func mark(_ text: String) -> String {
        let plain = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(plain.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }, radix: 16)
    }
}

extension BankLog {
    /// Banks sometimes send two messages about one payment.
    fileprivate mutating func isRepeat(_ message: BankMessage) -> Bool {
        let way = message.direction?.rawValue ?? ""
        let marks = [
            message.balance.map { "\(message.account)|\(way)|\(message.plain.minor)|\($0.minor)" },
            message.reference.map { "\($0)|\(way)|\(message.account)" },
        ].compactMap(\.self)
        defer { seen += marks.filter { !seen.contains($0) } }
        return marks.contains(where: seen.contains)
    }

    /// Banks shorten an account number in more than one way, and sometimes leave it out.
    fileprivate mutating func settleAccount(of message: inout BankMessage) {
        let same = accounts.indices.filter { index in
            let isNamed = message.bank != nil
            guard accounts[index].bank == message.bank ?? "Bank" || !isNamed else { return false }
            guard isNamed || message.digits != nil else { return false }
            guard let known = accounts[index].digits, let digits = message.digits else { return true }
            return known.hasSuffix(digits) || digits.hasSuffix(known)
        }
        guard same.count == 1, let index = same.first else { return }
        // Some banks leave their own name out of the message.
        message.bank = accounts[index].bank
        guard accounts[index].digits == nil, let digits = message.digits else { return message.digits = accounts[index].digits }
        let old = accounts[index].id
        accounts[index].digits = digits
        for place in logged.indices where logged[place].account == old { logged[place].account = accounts[index].id }
    }

    /// The two balances tell for certain whether the fee was already in the amount.
    fileprivate func settleAmount(of message: inout BankMessage) {
        guard message.direction == .moneyOut, let after = message.balance, let before = accounts.first(where: { $0.id == message.account })?.balance else { return }
        if [message.plain, message.amount].contains(before - after) { message.amount = before - after }
    }

    fileprivate mutating func note(_ message: BankMessage, on today: LocalDay) {
        guard let balance = message.balance else { return }
        let bank = message.bank ?? "Bank"
        // One of several accounts at this bank, and the message does not say which.
        if message.digits == nil, accounts.contains(where: { $0.bank == bank && $0.digits != nil }) { return }
        let account = BankAccount(bank: bank, digits: message.digits, balance: balance, day: message.day ?? today)
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return accounts.append(account) }
        if accounts[index].day <= account.day { accounts[index] = account }
    }

    fileprivate mutating func remember(_ move: Move, from message: BankMessage, on day: LocalDay, isOurs: Bool) {
        guard let direction = message.direction else { return }
        logged.append(Logged(move: move.id, account: message.account, direction: direction, plain: message.plain, day: day, mentions: message.mentions, isOurs: isOurs))
    }
}
