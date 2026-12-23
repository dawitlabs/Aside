import Foundation
import Testing
@testable import AsideCore

/// Made-up people and numbers in the wording the banks use.
@Suite struct BankReaderTests {
    struct Sample: Sendable {
        let text: String
        let direction: BankMessage.Direction
        let amount: Int
        let balance: Int?
        let account: String
        let who: String?
    }

    static let samples = [
        Sample(text: "Dear Lily your Account 1*****4321 has been debited with ETB 1,250.00 on 02/01/2027 at 09:12:44 to Corner Coffee House. Ref No FT27002ABC12. Your Current Balance is ETB 8,430.55. Thank you for Banking with CBE!",
               direction: .moneyOut, amount: 125_000, balance: 843_055, account: "CBE 4321", who: "Corner Coffee House"),
        Sample(text: "Dear Lily your Account 1*****4321 has been Credited with ETB 15,000.00 from Blue Trading PLC, on 01/01/2027 at 08:00:10 with Ref No FT27001XYZ98. Your Current Balance is ETB 23,430.55. Thank you for Banking with CBE!",
               direction: .moneyIn, amount: 1_500_000, balance: 2_343_055, account: "CBE 4321", who: "Blue Trading PLC"),
        Sample(text: "Dear Lily Stone You have successfully transferred ETB400.00 from account 1**4321 to account 1**8765 (Tom Rivers). Service charge of ETB 0.50 and VAT(15%) of ETB0.08 and Disaster Recovery(5%) of 0.03 with total of ETB400.61 .Your current balance is ETB2,749.04. Thanks for Banking with CBE.",
               direction: .moneyOut, amount: 40_061, balance: 274_904, account: "CBE 4321", who: "Tom Rivers"),
        Sample(text: "Dear Lily your Account 1****4321 has been debited with ETB 4016.8 including Service charge ETB14.00ETB0.70 and VAT(15%) ETB2.10. Your Current Balance is ETB 900.00. Thank you for Banking with CBE!",
               direction: .moneyOut, amount: 401_680, balance: 90_000, account: "CBE 4321", who: nil),
        Sample(text: "Dear Lily, your account 2*****79 was credited with ETB 3,000.00 from Telebirr by Reference DAA1AAAA1A. Available Balance: ETB 3,177.23. Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT00 For help, call 8397. Bank of Abyssinia.",
               direction: .moneyIn, amount: 300_000, balance: 317_723, account: "Abyssinia 79", who: "Telebirr"),
        Sample(text: "Dear Customer, your account 12****345 has been debited with ETB 780.00 for Merchant Payment to Green Fuel Station on 03-Jan-2027 11:20. Ref: 2700311B1B. Available balance: ETB 4,210.00. -Bank of Abyssinia",
               direction: .moneyOut, amount: 78_000, balance: 421_000, account: "Abyssinia 345", who: "Green Fuel Station"),
        Sample(text: "Dear Customer , You have transferred to other bank ETB  1,000  To 136500979 (TOM RIVERS STONE) In Bank of Abyssinia with charge of 6.50 VAT: 0.98  EDRRF 0.33 ETB. Your available Balance is  ETB 17,379.00. Receipt Link: https://awashpay.awashbank.com:8225/-2KL. Contact Center  8980.",
               direction: .moneyOut, amount: 100_781, balance: 1_737_900, account: "Awash", who: "Tom Rivers Stone"),
        Sample(text: "Dear Lily You have transferred ETB 250.00 to Anna Field (2519****8436) on 04/01/2027 14:41:07. Your transaction number is DBB2BBBB2B. The service fee is  ETB 1.74 and  15% VAT on the service fee is ETB 0.26. Your current E-Money Account  balance is ETB 468.16. Thank you for using telebirr Ethio telecom",
               direction: .moneyOut, amount: 25_200, balance: 46_816, account: "telebirr", who: "Anna Field"),
        Sample(text: "Dear Lily\nYou have received ETB 700.00 by transaction number DDD4DDDD4D on 2027-01-03 10:00:00 from Commercial Bank of Ethiopia to your telebirr Account 251900000000 - Lily Stone. Your current balance is ETB 1,168.16.",
               direction: .moneyIn, amount: 70_000, balance: 116_816, account: "telebirr", who: "Commercial Bank of Ethiopia"),
        Sample(text: "Dear Lily\nYou have recharged ETB 100.00 airtime for 900000000 on 04/01/2027 21:10:38. Your transaction number is DCC3CCCC3C. Your current  balance is  ETB 300.00. Thank you for using telebirr",
               direction: .moneyOut, amount: 10_000, balance: 30_000, account: "telebirr", who: "Airtime"),
        Sample(text: "Dear Customer, your account 5387****011 has been debited with ETB 2,000.00 on 2027-01-03. A service fee of ETB 16, VAT of ETB 2.4 and DRRF fee of ETB 0.8 have been applied. Your current balance is ETB 5,000.00. Dashen Bank",
               direction: .moneyOut, amount: 201_920, balance: 500_000, account: "Dashen 011", who: nil),
        Sample(text: "Dear Customer, ETB 780.00 has been reversed to your account 12****345 for transaction Ref: 2700311B1B. Available balance: ETB 4,990.00. -Bank of Abyssinia",
               direction: .moneyIn, amount: 78_000, balance: 499_000, account: "Abyssinia 345", who: nil),
    ]

    @Test(arguments: samples) func readsWhatTheBanksWrite(sample: Sample) throws {
        guard case .moved(let message) = BankReader.read(sample.text, today: today) else { Issue.record("Nothing read: \(sample.text.prefix(60))"); return }
        #expect(message.direction == sample.direction)
        #expect(message.amount == Money(minor: sample.amount))
        #expect(message.balance == sample.balance.map(Money.init(minor:)))
        #expect(message.account == sample.account)
        #expect(message.who == sample.who)
    }

    @Test(arguments: [
        "Your OTP is 482913. Do not share it. ETB 500.00 transfer pending.",
        "Your CBE Birr verification code is 482913. Do not share it with anyone.",
        "Get 20% cashback when you pay with CBE Birr! Download now https://cbe.example",
        "Win up to ETB 100,000 in the BoA savings lottery! Open an account today. -Bank of Abyssinia",
        "Dear Customer You have received ETB 5.00 airtime from 251900000000 on 03/01/2027. Thank you for using telebirr",
        "Dear Lily, your payment of ETB 90.00 failed because of insufficient balance. telebirr",
        "Hi, are you coming at 7?",
    ]) func ignoresWhatMovedNoMoney(text: String) { #expect(BankReader.read(text, today: today) == .nothing) }

    @Test func readsAmharic() {
        guard case .moved(let message) = BankReader.read("ውድ ሊሊ፣ የ50.00 ብር የአየር ሰዓት ለራስዎ ስልክ ገዝተዋል። ቀሪ ሂሳብዎ 120.00 ብር ነው። telebirr", today: today) else { Issue.record("Nothing read"); return }
        #expect(message.amount == cash(50) && message.balance == cash(120) && message.direction == .moneyOut)
    }

    @Test func aMissingDayOrAStrangeOneIsNotUsed() {
        for text in ["on 04/01/2031", "on 45/19/2027", "on 04/01/2020", ""] {
            guard case .moved(let message) = BankReader.read("Dear Lily You have paid ETB 5.00 to Shop One \(text). Your current balance is ETB 9.00. telebirr", today: today) else { Issue.record("Nothing read"); return }
            #expect(message.day == nil)
        }
    }
}

@Suite struct BankLogTests {
    func state(free: Int = 10_000) throws -> AppState {
        var book = Book(currency: .birr)
        try book.earn(entry(free, "Start", on: day(2026, 12, 1)))
        return AppState(book: book)
    }

    func paid(_ amount: String, to who: String = "Shop One", balance: String, bank: String = "Thank you for Banking with CBE!") -> String {
        "Dear Lily your Account 1*****4321 has been debited with ETB \(amount) to \(who). Your Current Balance is ETB \(balance). \(bank)"
    }

    @Test func logsAClearMessageOnce() throws {
        var state = try state()
        let text = paid("500.00", balance: "9,500.00")
        #expect(state.take([text], today: today, at: now).count == 1)
        #expect(state.take([text, text + " "], today: today, at: now).isEmpty)
        #expect(state.book.balances.free == cash(9500) && state.banks.total == cash(9500))
    }

    @Test func doesNotCountWhatWasTypedByHand() throws {
        var state = try state()
        try state.book.spend(entry(500, "Lunch"), on: .eatingOut)
        #expect(state.take([paid("500.00", balance: "9,500.00")], today: today, at: now).isEmpty)
        #expect(state.book.balances.free == cash(9500))
        #expect(state.take([paid("500.00", balance: "9,000.00")], today: today, at: now).count == 1)
        #expect(state.book.balances.free == cash(9000))
    }

    @Test func cashIsLoggedWithoutAsking() throws {
        var state = try state()
        let made = state.take(["Dear Lily, ATM withdrawal: your Account 1*****4321 was debited with ETB 2,000.00. Your Current Balance is ETB 8,000.00. Thank you for Banking with CBE!"], today: today, at: now)
        #expect(made.map(\.reason) == ["Cash"] && state.book.balances.free == cash(8000))
    }

    static let sent = "Dear Lily your Account 1*****4321 has been debited with ETB 700.00 to Lily Stone. Service charge of ETB 5.00. Your Current Balance is ETB 9,295.00. Thank you for Banking with CBE!"
    static let arrived = "Dear Lily You have received ETB 700.00 by transaction number DDD4DDDD4D from Commercial Bank of Ethiopia to your telebirr Account 2519. Your current balance is ETB 700.00."

    @Test(arguments: [[sent, arrived], [arrived, sent]]) func movingYourOwnMoneyOnlyCostsTheFee(texts: [String]) throws {
        var state = try state()
        state.take([texts[0]], today: today, at: now)
        state.take([texts[1]], today: today, at: now)
        #expect(state.book.balances.free == cash(9995) && state.banks.total == cash(9995))
        #expect(state.book.moves.filter { $0.kind != .correction }.map(\.reason) == ["Start", "Transfer fee"])
    }

    @Test func aPaymentAndAGiftOfTheSameSizeBothStay() throws {
        var state = try state()
        state.take([paid("700.00", balance: "9,300.00"), "Dear Lily You have received ETB 700.00 from Tom Rivers. Your transaction number is DEE5EEEE5E. Your current balance is ETB 700.00. telebirr"], today: today, at: now)
        #expect(state.book.moves.map(\.reason) == ["Start", "Shop One", "Tom Rivers"])
    }

    @Test func aBankThatLeavesOutItsNameIsStillLogged() throws {
        var state = try state()
        let text = "Dear Customer, your account 5387****011 has been debited with ETB 100.00 on 2027-01-04. Your current balance is ETB"
        state.take(["\(text) 900.00.", "Dear Customer, your account 5387****011 has been credited with ETB 50.00. Your current balance is ETB 950.00."], today: today, at: now)
        #expect(state.book.balances.free == cash(950) && state.banks.accounts.map(\.id) == ["Bank 011"])
    }

    @Test(arguments: [day(2027, 1, 23), day(2027, 1, 25), day(2027, 1, 27)])
    func theSalaryIsCountedOnce(arrival: LocalDay) throws {
        var state = try state(free: 100)
        try state.book.setSalary(cash(9000), reason: "Salary", dayOfMonth: 25, after: today)
        _ = state.book.run(through: arrival, at: now)
        state.take(["Dear Lily your Account 1*****4321 has been credited with ETB 8,870.00 from PAYROLL. Your Current Balance is ETB 8,970.00. Thank you for Banking with CBE!"], today: arrival, at: now)
        _ = state.book.run(through: day(2027, 1, 31), at: now)
        #expect(state.book.balances.free == cash(8970))
        #expect(state.book.salary?.nextDay == day(2027, 2, 25))
    }

    @Test func theBalanceDecidesWhetherAFeeWasIncluded() throws {
        var state = try state()
        let fee = "Dear Customer, your account 5387****011 has been debited with ETB 100.00 to Shop One. A service fee of ETB 5 has been applied. Your current balance is ETB"
        state.take([paid("1.00", balance: "9,999.00"), "\(fee) 900.00. Dashen Bank", "\(fee) 800.00. Dashen Bank"], today: today, at: now)
        #expect(state.book.moves.filter { $0.kind != .correction }.suffix(2).map(\.amount) == [cash(105), cash(100)])
    }

    @Test func theBalanceFollowsTheBanksAndKeepsWhatIsSetAside() throws {
        var state = try state()
        let plan = shoes()
        try state.book.add(plan)
        try state.book.setAside(entry(100), for: plan.id)
        state.take([paid("10.00", balance: "7,000.00")], today: today, at: now)
        #expect(state.book.balances.total == cash(7000) && state.book.balances.setAside(for: plan.id) == cash(100))
        try state.book.spend(entry(60, "Bread, in cash"), on: .groceries)
        #expect(state.book.balances.total == cash(6940))
        state.take([paid("10.00", balance: "7,000.00")], today: today, at: now)
        #expect(state.book.balances.total == cash(6940))
        state.take([paid("20.00", balance: "6,980.00")], today: today, at: now)
        #expect(state.book.balances.total == cash(6980) && state.book.balances.setAside(for: plan.id) == cash(100))
    }

    @Test func aMessageWithoutABalanceStillMovesIt() throws {
        var state = try state()
        state.take([paid("500.00", balance: "9,500.00")], today: today, at: now)
        state.take(["Dear Lily your Account 1*****4321 has been debited with ETB 200.00 to Shop Two. Ref No FT27002ABC12. Thank you for Banking with CBE!"], today: today, at: now)
        #expect(state.book.balances.free == cash(9300) && state.banks.total == cash(9300))
    }

    /// Nobody types a balance, so the old messages have to lead to it.
    @Test func oldMessagesGiveSomeoneNewTheirBalance() {
        var state = AppState(book: Book(currency: .birr))
        let old = [
            IncomingMessage(text: paid("300.00", balance: "1,700.00"), day: day(2026, 5, 9)),
            IncomingMessage(text: paid("200.00", balance: "1,500.00"), day: day(2026, 11, 2)),
        ]
        #expect(state.take(old, areHistory: true, today: today, at: now).count == 2)
        #expect(state.book.balances.free == cash(1500))
        #expect(state.book.moves.first?.amount == cash(2000) && state.book.moves.first?.day == day(2026, 5, 9))
        #expect(state.book.moves.filter { $0.kind == .correction }.count == 1)
    }

    @Test func splitsTheFileTheShortcutWrites() {
        let file = "###2027-01-04\nDear Z\n###2027-01-04\n###Jan 3, 2027 at 5:08 PM\nDear A\nline two\n###Your B\n###1/3/2027, 5:08 PM\nDear C"
        #expect(IncomingMessage.all(in: file, today: today) == [
            IncomingMessage(text: "Dear Z", day: day(2027, 1, 4)), IncomingMessage(text: "2027-01-04"),
            IncomingMessage(text: "Dear A\nline two", day: day(2027, 1, 3)), IncomingMessage(text: "Your B"), IncomingMessage(text: "1/3/2027, 5:08 PM\nDear C"),
        ])
        #expect(IncomingMessage.all(in: "Dear A one\nDear B two", today: today).map(\.text) == ["Dear A one", "Dear B two"])
        #expect(IncomingMessage.all(in: "\n", today: today).isEmpty)
    }

    @Test func keepsTheDayTheMessageArrived() throws {
        var state = try state()
        let made = state.take([IncomingMessage(text: paid("500.00", balance: "9,500.00"), day: day(2027, 1, 2))], today: today, at: now)
        #expect(made.map(\.day) == [day(2027, 1, 2)])
    }

    /// Someone who had a balance on 3 January, then brought in what the bank wrote before and since.
    @Test func oldMessagesFillInThePastAndLeaveTheBalance() throws {
        var book = Book(currency: .birr)
        try book.correctFree(to: entry(1000, "What I had at the start", on: day(2027, 1, 3)))
        var state = AppState(book: book)
        let old = [
            IncomingMessage(text: paid("300.00", balance: "1,700.00"), day: day(2026, 5, 9)),
            IncomingMessage(text: paid("200.00", balance: "1,500.00"), day: day(2026, 11, 2)),
            IncomingMessage(text: paid("500.00", balance: "1,000.00"), day: day(2027, 1, 3)),
        ]
        #expect(state.take(old, areHistory: true, today: today, at: now).map(\.day) == [day(2026, 5, 9), day(2026, 11, 2), day(2027, 1, 3)])
        #expect(state.book.balances.free == cash(1000))
        #expect(state.book.moves.first?.amount == cash(2000) && state.book.moves.first?.day == day(2026, 5, 9))
        #expect(state.book.spending(from: day(2026, 5, 1), through: day(2026, 5, 31)).total == cash(300))
        #expect(state.banks.total == cash(1000))

        #expect(state.take(old, areHistory: true, today: today, at: now).isEmpty)
        state.take([IncomingMessage(text: paid("40.00", balance: "960.00"), day: today)], areHistory: true, today: today, at: now)
        state.take([IncomingMessage(text: paid("10.00", balance: "1,510.00"), day: day(2026, 8, 8))], today: today, at: now)
        #expect(state.book.balances.free == cash(960) && state.book.moves.first?.amount == cash(2010))
        #expect(state.banks.total == cash(960))
    }

    @Test func anOldTransferBetweenYourOwnAccountsOnlyCostsTheFee() throws {
        var state = try state()
        let old = [Self.sent, Self.arrived].map { IncomingMessage(text: $0, day: day(2026, 6, 1)) }
        state.take(old, areHistory: true, today: today, at: now)
        #expect(state.book.balances.free == cash(9995))
        #expect(state.bankMoves().isEmpty && state.book.moves.last?.reason == "Transfer fee")
    }

    @Test func anOldBalanceDoesNotReplaceANewerOneFromTheSameDay() throws {
        var state = try state()
        state.take([IncomingMessage(text: paid("500.00", balance: "9,500.00"), day: today)], today: today, at: now)
        state.take([IncomingMessage(text: paid("20.00", balance: "10,000.00"), day: today)], areHistory: true, today: today, at: now)
        #expect(state.banks.total == cash(9500))
    }

    @Test func aBalanceCorrectedLaterAlreadyHoldsWhatCameBefore() throws {
        var state = try state()
        try state.book.correctFree(to: entry(700, "Counted again", on: today))
        state.take([IncomingMessage(text: paid("50.00", balance: "700.00"), day: today)], areHistory: true, today: today, at: now)
        #expect(state.book.balances.free == cash(700) && state.bankMoves().count == 1)
    }

    @Test func aDateThatDoesNotFitTheArrivalIsNotUsed() throws {
        var state = try state()
        let text = paid("50.00", balance: "700.00") + " on 12/11/2026"
        state.take([IncomingMessage(text: text, day: day(2026, 12, 11))], areHistory: true, today: today, at: now)
        #expect(state.bankMoves().map(\.day) == [day(2026, 12, 11)])
    }

    @Test func oldSalariesLeaveTheNextOneAlone() throws {
        var state = try state(free: 100)
        try state.book.setSalary(cash(9000), reason: "Salary", dayOfMonth: 25, after: today)
        state.take([IncomingMessage(text: "Dear Lily your Account 1*****4321 has been credited with ETB 8,870.00 from PAYROLL. Your Current Balance is ETB 8,970.00. Thank you for Banking with CBE!", day: day(2026, 10, 25))], areHistory: true, today: today, at: now)
        #expect(state.book.balances.free == cash(8970) && state.book.salary?.nextDay == day(2027, 1, 25))
    }

    /// Syncing brings in today's salary the same way as last year's.
    @Test func aSyncedSalaryTakesThePlaceOfThisMonths() throws {
        var state = try state(free: 100)
        try state.book.setSalary(cash(9000), reason: "Salary", dayOfMonth: 25, after: today)
        let text = "Dear Lily your Account 1*****4321 has been credited with ETB 8,870.00 from PAYROLL. Your Current Balance is ETB 8,970.00. Thank you for Banking with CBE!"
        state.take([IncomingMessage(text: text, day: day(2027, 1, 24))], areHistory: true, today: day(2027, 1, 24), at: now)
        _ = state.book.run(through: day(2027, 1, 31), at: now)
        #expect(state.book.balances.free == cash(8970) && state.book.salary?.nextDay == day(2027, 2, 25))
    }

    @Test func manyOldMessagesAllArrive() throws {
        var state = try state()
        let old = (0..<600).map { IncomingMessage(text: paid("\($0 % 90 + 1).00", to: "Shop \($0 % 40 + 10) Trading", balance: "\($0 + 1).00"), day: day(2024, 1, 1).adding(days: $0 / 3)) }
        state.take(old, areHistory: true, today: today, at: now)
        #expect(state.book.moves.count == 602 && state.book.balances.free == cash(600))
    }

    @Test func oneAccountWrittenInSeveralWaysStaysOne() throws {
        var state = try state()
        func credit(_ account: String, _ balance: String) -> String { "Dear Lily, your account\(account) was credited with ETB 5.00 from Tom Rivers. Available Balance: ETB \(balance). Awash Bank" }
        state.take([credit("", "105.00"), credit(" 1*****345", "110.00"), credit(" 1****45", "115.00"), credit("", "120.00")], today: today, at: now)
        #expect(state.banks.accounts.map(\.id) == ["Awash 345"] && state.banks.total == cash(120))
        state.take([credit(" 1*****999", "50.00"), credit("", "7.00")], today: today, at: now)
        #expect(state.banks.accounts.map(\.id) == ["Awash 345", "Awash 999"] && state.banks.total == cash(170))
        state.forgetAccount("Awash 999", today: today, at: now)
        #expect(state.banks.total == cash(120) && state.book.balances.free == cash(120))
    }

    @Test func theInboxKeepsMessagesUntilTheyAreSaved() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "in"), inbox = BankInbox(folder: folder, taken: root.appending(path: "taken"))
        #expect(try await inbox.collect().isEmpty)
        try Data("###one".utf8).write(to: folder.appending(path: "messages.txt"))
        try Data("mine".utf8).write(to: folder.appending(path: "photo.jpg"))
        #expect(try await inbox.collect().map(\.text) == ["###one"])
        try Data("###past".utf8).write(to: folder.appending(path: "History.txt"))
        try Data("###two".utf8).write(to: folder.appending(path: "messages.txt"))
        let drops = try await inbox.collect()
        #expect(Set(drops.map(\.text)) == ["###one", "###two", "###past"])
        #expect(drops.filter(\.isHistory).map(\.text) == ["###past"])
        await inbox.clear(drops.map(\.file))
        #expect(try await inbox.collect().isEmpty)
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "photo.jpg").path))
    }

    @Test func borrowedMoneyThatArrivesAtTheBankIsNotIncome() throws {
        var state = try state()
        try state.book.add(Loan(direction: .borrowed, person: "Tom", reason: "", day: nil, createdOn: today), of: entry(500))
        #expect(state.book.balances.free == cash(10_000))
        let text = "Dear Lily your Account 1*****4321 has been credited with ETB 500.00 from Tom Rivers. Your Current Balance is ETB 10,500.00. Thank you for Banking with CBE!"
        #expect(state.take([text], today: today, at: now).isEmpty)
        #expect(state.book.balances.free == cash(10_500))
    }

    @Test func aMerchantCodeIsNotALoginCode() throws {
        let text = "Dear Lily You have paid ETB 90.00 to Green Fuel Station, merchant code 123456. Your current balance is ETB 910.00. telebirr"
        guard case .moved(let message) = BankReader.read(text, today: today) else { Issue.record("Nothing read"); return }
        #expect(message.amount == cash(90) && message.balance == cash(910))
    }

    /// Two payments on the newest day: the later one holds the balance, whichever way the file runs.
    @Test(arguments: [false, true]) func theNewestBalanceWinsWhicheverWayTheFileRuns(isNewestFirst: Bool) throws {
        var state = try state()
        let parts = [
            "###2026-11-02\n" + paid("300.00", balance: "1,700.00"), "###2027-01-03\n" + paid("200.00", balance: "1,500.00"),
            "###2027-01-03\n" + paid("500.00", balance: "1,000.00"),
        ]
        let messages = IncomingMessage.all(in: (isNewestFirst ? parts.reversed() : parts).joined(separator: "\n"), today: today)
        #expect(state.bringIn(messages, today: today, at: now).made.count == 3)
        #expect(state.banks.total == cash(1000) && state.book.balances.free == cash(1000))
    }

    /// Aside had only been given the older half. The rest arrives in a later sync.
    @Test func theMissingNewerMonthsArriveInALaterSync() throws {
        var state = try state()
        let old = [IncomingMessage(text: paid("300.00", balance: "1,700.00"), day: day(2026, 10, 2))]
        let new = [IncomingMessage(text: paid("200.00", balance: "1,500.00"), day: day(2026, 11, 9)), IncomingMessage(text: paid("500.00", balance: "1,000.00"), day: day(2026, 12, 20))]
        state.bringIn(old, today: today, at: now)
        #expect(state.bringIn(new, today: today, at: now).made.map(\.day) == [day(2026, 11, 9), day(2026, 12, 20)])
        #expect(state.book.balances.free == cash(1000))
        #expect(state.book.spending(from: day(2026, 11, 1), through: day(2026, 12, 31)).total == cash(700))
    }

    @Test func tellsWhatWasNotLogged() throws {
        var state = try state()
        let advert = IncomingMessage(text: "Win up to ETB 100,000 in the lottery!", day: day(2026, 3, 2))
        let old = [
            advert, IncomingMessage(text: paid("300.00", balance: "1,700.00"), day: day(2026, 5, 9)),
            IncomingMessage(text: "Your OTP is 482913. ETB 500.00 transfer.", day: day(2026, 6, 1)), IncomingMessage(text: "2026-06-02T10:00:00"),
        ]
        for made in [1, 0] {
            let result = state.bringIn(old, today: today, at: now)
            #expect(result.made.count == made && result.messages == 3 && result.skipped == [advert])
            #expect(result.first == day(2026, 3, 2) && result.last == day(2026, 6, 1))
        }
    }

    /// Someone who synced with the older reader: one payment was dropped, and the account had no number yet.
    @Test func readsOldMessagesAgainAfterLearningMore() throws {
        var state = try state()
        func credit(_ account: String, _ balance: String) -> String { "Dear Lily, your account\(account) was credited with ETB 5.00 from Tom Rivers. Available Balance: ETB \(balance). Awash Bank" }
        let known = [credit("", "105.00"), credit(" 1*****345", "110.00")].map { IncomingMessage(text: $0, day: day(2026, 5, 9)) }
        let dropped = IncomingMessage(text: "Dear Lily You have paid ETB 90.00 to Green Fuel Station, merchant code 123456. Your current balance is ETB 910.00. telebirr", day: day(2026, 5, 10))
        #expect(state.bringIn(known, today: today, at: now).made.count == 2)
        state.bankLog?.readBy = nil
        state.bankLog?.seen.insert(AppState.mark(dropped.text))
        #expect(state.bringIn(known + [dropped], today: today, at: now).made.map(\.reason) == ["Green Fuel Station"])
        #expect(state.bringIn(known + [dropped], today: today, at: now).made.isEmpty)
        #expect(state.book.balances.free == state.banks.total)
    }

    @Test func showsTheEntriesOfOneAccount() throws {
        var state = try state()
        state.take([paid("300.00", balance: "1,700.00"), paid("200.00", to: "Shop Two", balance: "500.00", bank: "Awash Bank")].map { IncomingMessage(text: $0) }, today: today, at: now)
        #expect(state.banks.accounts.count == 2 && state.bankMoves().count == 2)
        #expect(state.banks.accounts.map { state.bankMoves(of: $0.id).map(\.amount) } == [[cash(300)], [cash(200)]])
        #expect(state.bankMoves(of: "Nobody").isEmpty)
    }

    @Test func survivesSaving() throws {
        var state = try state()
        state.take([paid("500.00", balance: "9,500.00")], today: today, at: now)
        #expect(try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(state)) == state)
    }
}

extension AppState {
    @discardableResult
    fileprivate mutating func take(_ texts: [String], today: LocalDay, at now: Date) -> [Move] {
        take(texts.map { IncomingMessage(text: $0) }, today: today, at: now)
    }
}
