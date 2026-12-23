import Foundation

public struct BankAccount: Identifiable, Codable, Equatable, Sendable {
    public let bank: String
    public internal(set) var digits: String?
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
    var seen: Set<String> = []
    var logged: [Logged] = []
    /// Which reader went through the old messages last.
    var readBy: Int?
    /// The day the owner started. What the banks wrote before it is history.
    var startedOn: LocalDay?

    public var total: Money { accounts.map(\.balance).total() }
}

/// What came of bringing in old messages.
public struct BankImport: Equatable, Sendable {
    public internal(set) var made: [Move] = []
    public internal(set) var messages = 0
    public internal(set) var first: LocalDay?
    public internal(set) var last: LocalDay?
    /// They name an amount, but Aside saw no money move. Never saved, because they are private messages.
    public internal(set) var skipped: [IncomingMessage] = []
}

extension AppState {
    public var banks: BankLog { bankLog ?? BankLog() }

    /// Logs every message that moved money, without asking, and makes the balance what the banks say it is.
    /// What happened before the owner started only fills in the past. Returns the moves it made.
    @discardableResult
    public mutating func take(_ messages: [IncomingMessage], areHistory: Bool = false, today: LocalDay, at now: Date) -> [Move] {
        var skipped: [IncomingMessage] = []
        return take(messages, areHistory: areHistory, today: today, at: now, skipped: &skipped)
    }

    public mutating func bringIn(_ old: [IncomingMessage], today: LocalDay, at now: Date) -> BankImport {
        // One without a day is only a header, with nothing written under it.
        let days = old.compactMap(\.day)
        var result = BankImport(messages: days.count, first: days.min(), last: days.max())
        // The last message of a day holds its balance, so the order within a day matters too.
        let steps = zip(days, days.dropFirst())
        let isNewestFirst = steps.count { $0 > $1 } > steps.count { $0 < $1 }
        result.made = take(isNewestFirst ? old.reversed() : old, areHistory: true, today: today, at: now, skipped: &result.skipped)
        return result
    }

    private mutating func take(_ messages: [IncomingMessage], areHistory: Bool, today: LocalDay, at now: Date, skipped: inout [IncomingMessage]) -> [Move] {
        var log = banks
        let readsAgain = areHistory && (log.readBy ?? 1) < BankReader.version
        if areHistory { log.readBy = BankReader.version }
        var made: [Move] = []
        let startedOn = log.startedOn ?? book.moves.first?.day ?? today
        log.startedOn = startedOn
        var history = Money.zero, oldest = startedOn
        // A balance that was corrected later already holds everything up to that day.
        let settledOn = max(startedOn, book.moves.last { $0.kind == .correction }?.day ?? startedOn)
        let known = log.accounts
        // Old messages are compared with each other, and not with the newest balance.
        if areHistory { for index in known.indices { log.accounts[index].day = LocalDay(year: 1, month: 1, day: 1) } }
        for incoming in areHistory ? messages.sorted(by: { ($0.day ?? today) < ($1.day ?? today) }) : messages {
            let mark = Self.mark(incoming.text)
            let wasSeen = log.seen.contains(mark)
            guard !wasSeen || readsAgain else { continue }
            log.seen.insert(mark)
            switch BankReader.read(incoming.text, today: incoming.day ?? today) {
            case .nothing:
                // Read again next time, by a reader that may know more.
                log.seen.remove(mark)
                if areHistory, BankReader.namesAnAmount(incoming.text) { skipped.append(incoming) }
            case .balanceOnly(var message):
                message.day = Self.day(of: message, in: incoming)
                log.settleAccount(of: &message)
                log.note(message, on: today)
            case .moved(var message):
                message.day = Self.day(of: message, in: incoming)
                let written = message
                log.settleAccount(of: &message)
                let isRepeat = log.isRepeat(message, orAs: wasSeen ? written : nil)
                log.settleAmount(of: &message)
                log.note(message, on: today)
                guard !isRepeat else { continue }
                let day = message.day ?? today
                let isOld = day < startedOn || (areHistory && day <= settledOn)
                if message.balance == nil { log.carry(message, on: day) }
                var change = Money.zero
                if let move = file(message, in: &log, on: day, at: now, change: &change) { made.append(move) }
                if isOld {
                    history += change
                    oldest = min(oldest, day)
                }
            }
        }
        // An old message from the same day must not replace the balance from a newer one.
        for (index, account) in known.enumerated() where areHistory && log.accounts[index].day <= account.day {
            log.accounts[index].balance = account.balance
            log.accounts[index].day = account.day
        }
        let isNew = !made.isEmpty || log.accounts != known
        if areHistory, isNew, !log.accounts.isEmpty { history = book.balances.total - log.total }
        if oldest < startedOn || history != .zero { book.openEarlier(on: oldest, before: history, at: now) }
        if log.logged.count > 3000 { log.logged = log.logged.sorted { $0.day < $1.day }.suffix(3000) }
        bankLog = log
        if isNew { matchBanks(on: today, at: now) }
        return made
    }

    /// The banks know the balance. Money that is set aside stays set aside.
    private mutating func matchBanks(on today: LocalDay, at now: Date) {
        guard !banks.accounts.isEmpty else { return }
        _ = try? book.correctFree(to: Entry(banks.total - book.balances.setAside, reason: "Matched with the bank", day: today, at: now))
    }

    /// The newest entries that came from messages, of one account or of all.
    public func bankMoves(of account: BankAccount.ID? = nil) -> [Move] {
        let ids = Set(banks.logged.filter { account == nil || $0.account == account }.map(\.move))
        return book.moves.reversed().filter { ids.contains($0.id) }.sorted { $0.day > $1.day }
    }

    public mutating func forgetAccount(_ id: BankAccount.ID, today: LocalDay, at now: Date) {
        bankLog?.accounts.removeAll { $0.id == id }
        matchBanks(on: today, at: now)
    }

    private mutating func file(_ message: BankMessage, in log: inout BankLog, on day: LocalDay, at now: Date, change: inout Money) -> Move? {
        if let known = alreadyLogged(message, on: day, in: log) {
            log.remember(known, from: message, on: day, isOurs: false)
            return nil
        }
        if let half = log.logged.lastIndex(where: { isOwnTransfer($0, message, on: day) }) {
            return cancel(log.logged.remove(at: half), with: message, on: day, at: now, change: &change)
        }
        let entry = Entry(message.amount, reason: message.reason, day: day, at: now)
        let move: Move?
        if message.direction == .moneyIn {
            move = message.isSalary ? (try? book.receiveSalary(entry)) : (try? book.earn(entry))
        } else {
            move = try? book.spend(entry, on: suggestedCategory(for: message))
        }
        if let move {
            change = move.changeInFree
            log.remember(move, from: message, on: day, isOurs: true)
        }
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
    private mutating func cancel(_ half: BankLog.Logged, with message: BankMessage, on day: LocalDay, at now: Date, change: inout Money) -> Move? {
        let logged = book.moves.last { $0.id == half.move }
        let sent = half.direction == .moneyOut ? logged?.amount ?? half.plain : message.amount
        if let logged, (try? book.remove(half.move)) != nil { change = .zero - logged.changeInFree }
        guard sent > half.plain, let fee = try? book.spend(Entry(sent - half.plain, reason: "Transfer fee", day: day, at: now), on: .bills) else { return nil }
        change += fee.changeInFree
        return fee
    }

    /// Something typed by hand, bought from a plan or added by a schedule must not be counted twice.
    private func alreadyLogged(_ message: BankMessage, on day: LocalDay, in log: BankLog) -> Move? {
        book.moves.last { move in
            guard move.amount == message.amount || move.amount == message.plain else { return false }
            let isSameWay = switch move.kind {
            case .income, .loanIn, .borrowed: message.direction == .moneyIn
            case .expense, .purchase, .loanOut, .repaid: message.direction == .moneyOut
            case .setAside, .putBack, .correction: false
            }
            return isSameWay && abs(move.day.days(until: day)) <= (move.schedule == nil ? 1 : 4) && !log.logged.contains { $0.move == move.id }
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

    /// 03/05 can be two different days. A bank writes within a few days, so anything else means the date was misread.
    private static func day(of message: BankMessage, in incoming: IncomingMessage) -> LocalDay? {
        guard let written = message.day, let arrived = incoming.day else { return message.day ?? incoming.day }
        return (0...3).contains(written.days(until: arrived)) ? written : arrived
    }

    /// The same on every launch, unlike Swift's own hash.
    static func mark(_ text: String) -> String {
        let plain = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(plain.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }, radix: 16)
    }
}

extension BankLog {
    /// Banks sometimes send two messages about one payment. `written` is a message that was read before, as it named its account.
    fileprivate mutating func isRepeat(_ message: BankMessage, orAs written: BankMessage?) -> Bool {
        let marks = marks(of: message, under: message.account)
        defer { seen.formUnion(marks) }
        if marks.contains(where: seen.contains) { return true }
        guard let written else { return false }
        // The account may have had a shorter name back then.
        let names = [written.account, BankAccount.name(message.bank ?? "Bank", nil)]
        return names.contains { self.marks(of: message, under: $0).contains(where: seen.contains) }
            || logged.contains { $0.direction == message.direction && $0.plain == message.plain && $0.day == message.day }
    }

    private func marks(of message: BankMessage, under account: String) -> [String] {
        let way = message.direction?.rawValue ?? ""
        return [
            message.balance.map { "\(account)|\(way)|\(message.plain.minor)|\($0.minor)" },
            message.reference.map { "\($0)|\(way)|\(account)" },
        ].compactMap(\.self).map(AppState.mark)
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

    /// Some messages say what moved and leave the balance out.
    fileprivate mutating func carry(_ message: BankMessage, on day: LocalDay) {
        guard let index = accounts.firstIndex(where: { $0.id == message.account }), accounts[index].day <= day else { return }
        accounts[index].balance += message.direction == .moneyIn ? message.amount : .zero - message.amount
        accounts[index].day = day
    }

    fileprivate mutating func remember(_ move: Move, from message: BankMessage, on day: LocalDay, isOurs: Bool) {
        guard let direction = message.direction else { return }
        logged.append(Logged(move: move.id, account: message.account, direction: direction, plain: message.plain, day: day, mentions: message.mentions, isOurs: isOurs))
    }
}
