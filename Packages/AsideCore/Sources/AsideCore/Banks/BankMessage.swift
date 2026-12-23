import Foundation

/// One text message from a bank or wallet, and what could be read from it.
public struct BankMessage: Equatable, Sendable {
    public enum Direction: String, Codable, Sendable { case moneyIn, moneyOut }

    public let text: String
    public internal(set) var direction: Direction?
    /// Everything that left or arrived, fees included.
    public internal(set) var amount: Money
    /// The amount without fees, which is what the other side of a transfer shows.
    var plain: Money
    public internal(set) var balance: Money?
    public internal(set) var bank: String?
    var digits: String?
    public internal(set) var who: String?
    var reference: String?
    public internal(set) var day: LocalDay?
    var isBill = false
    var isSalary = false
    var isCash = false
    /// Every bank and account number in the text, to recognise the other half of a transfer.
    var mentions: [String] = []

    var reason: String { who ?? (isCash ? "Cash" : account) }

    public var account: String { BankAccount.name(bank ?? "Bank", digits) }
}

public enum BankReading: Equatable, Sendable {
    /// A code, an advert, a failed payment or anything else that moved no money.
    case nothing
    case balanceOnly(BankMessage)
    case moved(BankMessage)
}

/// A message as it arrived, with the day the shortcut wrote above it.
public struct IncomingMessage: Equatable, Sendable {
    public let text: String
    public let day: LocalDay?

    public init(text: String, day: LocalDay? = nil) {
        self.text = text
        self.day = day
    }

    /// Splits what the shortcut wrote. Each message starts with ### and the date, and greetings help if those are missing.
    public static func all(in file: String, today: LocalDay) -> [IncomingMessage] {
        let marked = file.contains("###") ? file : file.replacingOccurrences(of: #"\n(?=(?:Dear|ውድ)\b)"#, with: "###", options: .regularExpression)
        return marked.components(separatedBy: "###").compactMap { part in
            let whole = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !whole.isEmpty else { return nil }
            let lines = whole.split(separator: "\n", maxSplits: 1).map(String.init)
            // A date with slashes could mean two different days, so it is not used.
            guard lines.count == 2, lines[0].count < 50, !lines[0].contains("/"), let day = BankReader.day(in: lines[0], today: today, within: 36_500) else { return IncomingMessage(text: whole) }
            return IncomingMessage(text: lines[1].trimmingCharacters(in: .whitespacesAndNewlines), day: day)
        }
    }
}

/// Reads the wording Ethiopian banks and wallets use. A message without a balance or a reference is not trusted.
public enum BankReader {
    /// Goes up when more wordings are understood, so that old messages are read again.
    static let version = 2

    private static let number = #"\d[\d,]*(?:\.\d{1,2})?"#
    private static let birr = #"(?:ETB|Birr|Br\.?)\s*"#
    private static let wentOut = #"debited|debit transaction|you have (?:successfully )?(?:transferred|transfered|sent|paid|bought|purchased|recharged|withdrawn)|withdrawal|ከፍለዋል|ልከዋል|አስተላልፈዋል|ገዝተዋል"#
    private static let cameIn = #"credited|credit transaction|you have (?:successfully )?received|deposited|reversed|refunded|ተቀብለዋል|ገቢ ተደርጓል"#

    /// Names as they appear in the messages themselves. Longer names come first where one contains another.
    private static let banks: [(name: String, pattern: String)] = [
        ("CBE Birr", "cbe ?birr"), ("CBE", "cbe|commercial bank of ethiopia|combanketh"), ("telebirr", "tele ?birr|e-money account|ethiotelecom"),
        ("Awash", "awash"), ("Dashen", "dashen|amole"), ("Abyssinia", "abyssinia|boa"), ("Wegagen", "wegagen"), ("Hibret", "hibret|united bank"),
        ("Nib", "nib"), ("Zemen", "zemen"), ("Anbesa", "anbesa|lion international"), ("Coopbank", "coop ?bank|cooperative bank of oromia"),
        ("Oromia", "oromia"), ("Bunna", "bunna"), ("Berhan", "berhan"), ("Abay", "abay"), ("Addis", "addis (?:international )?bank"), ("Enat", "enat"),
        ("Global", "global bank"), ("ZamZam", "zamzam"), ("Shabelle", "shabelle"), ("Goh Betoch", "goh betoch"), ("Hijra", "hijra"),
        ("Ahadu", "ahadu"), ("Siinqee", "sii?nqee"), ("Tsedey", "tsedey"), ("Tsehay", "tsehay"), ("Amhara", "amhara bank"), ("Gadaa", "gadaa"),
        ("Omo", "omo bank"), ("Sidama", "sidama bank"), ("Rammis", "rammis"), ("Siket", "siket"), ("Development Bank", "development bank"),
        ("M-PESA", "m-?pesa"), ("HelloCash", "hello ?cash"), ("E-Birr", "e-?birr"),
    ]

    public static func read(_ message: String, today: LocalDay) -> BankReading {
        let text = message.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var found = BankMessage(text: text, amount: .zero, plain: .zero)
        found.balance = last(#"(?:balance|\bbal\b).{0,45}?"# + birr + "(\(number))", in: text) ?? last("ቀሪ.{0,30}?(\(number))", in: text)
        let named = named(in: text)
        found.bank = bank(among: named, in: text)
        found.digits = first(#"your (?:\w+ )?account(?: number)?\W{0,3}(\d*\*+\d+)"#, in: text)?.split(separator: "*").last.map(String.init)

        // "Merchant code 123456" is part of a real payment, which also tells the balance.
        if found.balance == nil, isCode(text) { return .nothing }
        if matches("failed|declined|unsuccessful|insufficient|not completed|pending", in: text) { return .nothing }
        guard let phrase = verb(in: text) else { return found.balance == nil ? .nothing : .balanceOnly(found) }
        if phrase.isIn, matches("received.{0,30}airtime", in: text) { return .nothing }
        found.direction = phrase.isIn ? .moneyIn : .moneyOut
        guard let stated = amount(around: phrase.range, in: text), stated > .zero else { return found.balance == nil ? .nothing : .balanceOnly(found) }

        if found.digits == nil, !phrase.isIn {
            found.digits = first(#"from account\W{0,3}(\d*\*+\d+)"#, in: text)?.split(separator: "*").last.map(String.init)
        }
        let fees = phrase.isIn || matches("includ", in: text) ? .zero : fees(in: text)
        found.plain = stated
        found.amount = phrase.isIn ? stated : last("total of (?:\(birr))?(\(number))", in: text).flatMap { $0 >= stated ? $0 : nil } ?? stated + fees
        found.reference = first(#"(?:ref(?:erence)?(?: no)?|transaction number(?: is)?)\W*([A-Z0-9]{8,})"#, in: text)
        found.day = day(in: text, today: today)
        found.isSalary = phrase.isIn && matches("payroll|salary|ደመወዝ", in: text)
        found.isBill = !phrase.isIn && matches("airtime|package|የአየር ሰዓት", in: text)
        found.who = found.isBill ? (matches("package", in: text) ? "Internet package" : "Airtime") : who(isIn: phrase.isIn, in: text)

        found.isCash = !phrase.isIn && found.who == nil && matches(#"\batm\b|withdraw|\bcash\b"#, in: text)
        found.mentions = named.map(\.name) + captures(#"\*+(\d+)"#, in: text)
        return found.balance == nil && found.reference == nil ? .nothing : .moved(found)
    }

    private static func isCode(_ text: String) -> Bool { matches(#"(?:otp|code|pin|password)\s*(?:is|:)?\s*\d{4,}"#, in: text) }

    /// Talks about an amount of money. Login codes never do, as far as anyone should see.
    static func namesAnAmount(_ text: String) -> Bool {
        !isCode(text) && (matches("\(birr)\(number)", in: text) || matches("\(number) ?(?:ETB|birr|ብር)", in: text))
    }

    private static func verb(in text: String) -> (range: NSRange, isIn: Bool)? {
        let out = ranges(wentOut, in: text).first, into = ranges(cameIn, in: text).first
        guard let out else { return into.map { ($0, true) } }
        guard let into, into.location < out.location else { return (out, false) }
        return (into, true)
    }

    /// Usually right after the verb, as in "debited with ETB 50". Some say "ETB 50 has been credited".
    private static func amount(around verb: NSRange, in text: String) -> Money? {
        let whole = text as NSString
        let before = whole.substring(to: verb.location)
        if let money = last("(?:\(birr))(\(number)) (?:has been|was|is) $", in: before) { return money }
        if let money = first("(\(number)) ብር", in: text).flatMap(money) { return money }
        let after = whole.substring(from: verb.location)
        // A balance is never the amount that moved.
        let part = after.range(of: "balance", options: .caseInsensitive).map { String(after[..<$0.lowerBound]) } ?? after
        return first("(?:\(birr))(\(number))", in: part).flatMap(money)
    }

    private static func fees(in text: String) -> Money {
        let clean = text.replacingOccurrences(of: #"\(?\d+(?:\.\d+)?\s*%\)?"#, with: " ", options: .regularExpression)
        let kinds = "vat on the service fee|vat|service charge|service fee|disaster recovery|e?drrf(?: fee)?|commission|charge"
        return captures(#"(?:\#(kinds))\s*(?:of|is|:)?\s*(?:\#(birr))?(\#(number))"#, in: clean).compactMap(money).total()
    }

    private static let anyBank = #"(?<![a-z])(?:"# + banks.map(\.pattern).joined(separator: "|") + ")"

    /// One pass finds the few names that are there, so that the other thirty are not searched for one by one.
    private static func named(in text: String) -> [(name: String, pattern: String)] {
        let whole = text as NSString
        let hits = Set(ranges(anyBank, in: text).map { whole.substring(with: $0).lowercased() }).joined(separator: " | ")
        return hits.isEmpty ? [] : banks.filter { matches(#"(?<![a-z])(?:\#($0.pattern))"#, in: hits) }
    }

    private static func bank(among banks: [(name: String, pattern: String)], in text: String) -> String? {
        let whole = text as NSString
        var best: (name: String, end: Int)?
        for bank in banks {
            for range in ranges(#"(?<![a-z])(?:\#(bank.pattern))"#, in: text) {
                // "to X in Awash Bank" names the other side, "your telebirr account" does not.
                let start = max(range.location - 28, 0)
                let before = whole.substring(with: NSRange(location: start, length: range.location - start))
                guard !matches(#"\b(?:to|in|from|via|into)\b(?!.*\byour\b)[^.]*$"#, in: before) else { continue }
                let end = range.location + range.length
                if best.map({ end > $0.end }) ?? true { best = (bank.name, end) }
            }
        }
        return best?.name
    }

    private static func who(isIn: Bool, in text: String) -> String? {
        let start = isIn ? "from" : "(?:to|purchased from)"
        let names = captures(#"\b\#(start) ([^.,;(]*(?:\([^)]*\))?)"#, in: text)
        for raw in names {
            var name = raw
            let hasNumber = matches(#"^(?:your |the )?(?:account|\d)"#, in: name)
            if hasNumber { name = first(#"\(([^)*]+)\)"#, in: name) ?? "" }
            name = name.replacingOccurrences(of: #"\s*(?:\(| on | with | by | via | to | in | at | for |\bref\b).*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: " -:'\""))
            guard name.count(where: \.isLetter) >= 3, !matches("^(?:your|other bank|download|account|etb)", in: name) else { continue }
            let isShouting = name == name.uppercased() && name.contains(" ")
            return isShouting || name == name.lowercased() ? name.capitalized : name
        }
        return nil
    }

    /// Only a believable day counts: not in the future, and not much older than the message.
    static func day(in text: String, today: LocalDay, within days: Int = 62) -> LocalDay? {
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        var found: LocalDay?
        if let parts = groups(#"\b(\d{4})-(\d{2})-(\d{2})"#, in: text), let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) {
            found = LocalDay(year: year, month: month, day: day)
        } else if let parts = groups(#"\b(\d{1,2})[/-](\d{1,2})[/-](\d{4})"#, in: text), let day = Int(parts[0]), let month = Int(parts[1]), let year = Int(parts[2]) {
            found = LocalDay(year: year, month: month, day: day)
        } else if let parts = groups(#"\b(\d{1,2})[- ]([A-Za-z]{3})[a-z]*[- ,]+(\d{4})"#, in: text), let day = Int(parts[0]), let year = Int(parts[2]),
                  let month = months.firstIndex(of: parts[1].lowercased()) {
            found = LocalDay(year: year, month: month + 1, day: day)
        } else if let parts = groups(#"\b([A-Za-z]{3})[a-z]* (\d{1,2}),? (\d{4})"#, in: text), let day = Int(parts[1]), let year = Int(parts[2]),
                  let month = months.firstIndex(of: parts[0].lowercased()) {
            found = LocalDay(year: year, month: month + 1, day: day)
        }
        guard let found, (1...12).contains(found.month), (1...31).contains(found.day), (0...days).contains(found.days(until: today)) else { return nil }
        return found
    }

    private static func money(_ text: String) -> Money? { Receipt.amounts(in: text, currency: .birr).first }

    private static func last(_ pattern: String, in text: String) -> Money? { captures(pattern, in: text).last.flatMap(money) }

    private static func matches(_ pattern: String, in text: String) -> Bool { !ranges(pattern, in: text).isEmpty }

    private static func ranges(_ pattern: String, in text: String) -> [NSRange] { results(pattern, in: text).map(\.range) }

    private static func first(_ pattern: String, in text: String) -> String? { captures(pattern, in: text).first }

    private static func captures(_ pattern: String, in text: String) -> [String] {
        results(pattern, in: text).compactMap { $0.range(at: 1).location == NSNotFound ? nil : (text as NSString).substring(with: $0.range(at: 1)) }
    }

    private static func groups(_ pattern: String, in text: String) -> [String]? {
        results(pattern, in: text).first.map { match in (1..<match.numberOfRanges).map { (text as NSString).substring(with: match.range(at: $0)) } }
    }

    /// Compiling a pattern costs more than using it. `NSCache` may be used from any thread.
    nonisolated(unsafe) private static let expressions = NSCache<NSString, NSRegularExpression>()

    private static func results(_ pattern: String, in text: String) -> [NSTextCheckingResult] {
        let key = pattern as NSString
        guard let expression = try? expressions.object(forKey: key) ?? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        expressions.setObject(expression, forKey: key)
        return expression.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }
}
