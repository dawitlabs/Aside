import Foundation
import Testing
@testable import AsideCore

@Suite struct LoanTests {
    func loan(_ direction: Loan.Direction, on date: LocalDay? = nil) -> Loan {
        Loan(direction: direction, person: "Sam", reason: "", day: date, createdOn: today)
    }

    @Test func lentMoneyLeavesAndComesBack() throws {
        var book = try book(free: 500)
        let loan = loan(.lent)
        try book.add(loan, of: entry(200, ""))
        #expect(book.balances.free == cash(300) && book.left(of: loan) == cash(200))
        try book.payBack(entry(50, ""), for: loan.id)
        #expect(book.balances.free == cash(350) && book.left(of: loan) == cash(150))
        #expect(throws: BookProblem.moreThanOwed(cash(150))) { try book.payBack(entry(151), for: loan.id) }
        try book.payBack(entry(150), for: loan.id)
        #expect(book.balances.free == cash(500) && book.openLoans(.lent).isEmpty)
        #expect(book.spending(from: today, through: today).total == .zero)
    }

    @Test func borrowedMoneyLeavesTheBalanceAlone() throws {
        var book = try book(free: 10)
        let loan = loan(.borrowed)
        try book.add(loan, of: entry(90))
        #expect(book.balances.free == cash(10) && book.left(of: loan) == cash(90))
        #expect(throws: BookProblem.moreThanOwed(cash(90))) { try book.payBack(entry(91), for: loan.id) }
        try book.payBack(entry(40), for: loan.id)
        #expect(book.balances.free == cash(10) && book.left(of: loan) == cash(50))
        try book.payBack(entry(50), for: loan.id)
        #expect(book.balances.free == cash(10) && book.openLoans(.borrowed).isEmpty)
        #expect(book.spending(from: today, through: today).total == .zero)
    }

    /// One loan before the balance was corrected, one after it, and money lent, which still counts.
    @Test func anOlderSaveStopsCountingBorrowedMoney() async throws {
        var book = try book(free: 10)
        let settled = loan(.borrowed), open = loan(.borrowed), given = loan(.lent)
        try book.add(settled, of: entry(90))
        try book.payBack(entry(20), for: settled.id)
        try book.correctFree(to: entry(500, "Matched with the bank"))
        try book.add(open, of: entry(30))
        try book.add(given, of: entry(5))
        var text = String(decoding: try JSONEncoder().encode(AppState(book: book)), as: UTF8.self)
        text = text.replacingOccurrences(of: "\"borrowed\":{", with: "\"loanIn\":{").replacingOccurrences(of: "\"repaid\":{", with: "\"loanOut\":{").replacingOccurrences(of: "\"version\":3", with: "\"version\":2")
        // Version 2 had added 90 and taken 20 before the correction, which was that much smaller.
        text = text.replacingOccurrences(of: "\"amount\":49000", with: "\"amount\":42000")
        let folder = temporaryFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: folder.appending(path: "book.json"))
        let store = StateStore(directory: folder, currency: .birr)
        let state = try await store.load().state
        #expect(text.contains("loanIn") && text.contains("42000"))
        #expect(state.book.balances.free == cash(495))
        #expect(state.book.left(of: settled) == cash(70) && state.book.left(of: open) == cash(30) && state.book.left(of: given) == cash(5))
        try await store.save(state)
        #expect(try await store.load().state == state)
    }

    @Test func forgivingKeepsTheBalanceAndDeletingUndoesIt() throws {
        var book = try book(free: 500)
        let given = loan(.lent), mistake = loan(.lent)
        try book.add(given, of: entry(100))
        try book.add(mistake, of: entry(100))
        try book.forgive(given.id)
        try book.removeLoan(mistake.id)
        #expect(book.balances.free == cash(400) && book.openLoans(.lent).isEmpty && book.loans.count == 1)
    }

    @Test func remindsOnTheDay() throws {
        var book = try book(free: 500)
        try book.add(loan(.lent, on: day(2027, 1, 9)), of: entry(100))
        let planner = NoticePlanner(format: MoneyFormat(currency: .dollar, locale: Locale(identifier: "en_US")), settings: NoticeSettings(), calendar: utc)
        let first = try #require(planner.upcoming(book, after: today.date(hour: 8, in: utc)).first)
        #expect(first.title == "Sam owes you $100" && first.at == day(2027, 1, 9).date(hour: 9, in: utc))
    }
}

@Suite struct PaceTests {
    func paid(free: Int, _ plans: Plan...) throws -> Book {
        var book = try book(free: free)
        for plan in plans { try book.add(plan) }
        try book.setSalary(cash(900), reason: "Salary", dayOfMonth: 14, after: today)
        return book
    }

    @Test func needsASalary() throws { #expect(try book(free: 100).pace(today: today) == nil) }

    @Test func keepsMoneyForBillsSavingsAndDebts() throws {
        let plan = shoes(on: nil)
        var book = try paid(free: 1000, plan)
        try book.add(Schedule(kind: .expense(.bills), amount: cash(200), reason: "Rent", cadence: .monthly, start: day(2027, 1, 10)))
        try book.add(Schedule(kind: .expense(.bills), amount: cash(500), reason: "After payday", cadence: .monthly, start: day(2027, 1, 14)))
        try book.add(Schedule(kind: .topUp(plan: plan.id), amount: cash(50), reason: "", cadence: .weekly, start: day(2027, 1, 8)))
        try book.add(Loan(direction: .borrowed, person: "Sam", reason: "", day: day(2027, 1, 12), createdOn: today), of: entry(100))
        let pace = try #require(book.pace(today: today))
        #expect(pace.days == 10 && pace.bills == cash(200) && pace.savings == cash(50) && pace.owed == cash(100))
        #expect(pace.available == cash(650) && pace.perDay == cash(65))
    }

    @Test func todaysSpendingComesOffTodayOnly() throws {
        var book = try paid(free: 1000)
        try book.spend(entry(30), on: .fun)
        let pace = try #require(book.pace(today: today))
        #expect(pace.perDay == cash(100) && pace.leftToday == cash(70))
        #expect(book.pace(today: day(2027, 1, 5))?.perDay == cash(107))
    }

    @Test func saysWhenMoneyWillNotLast() throws {
        var book = try paid(free: 100)
        try book.add(Schedule(kind: .expense(.bills), amount: cash(200), reason: "Rent", cadence: .monthly, start: day(2027, 1, 10)))
        let pace = try #require(book.pace(today: today))
        #expect(pace.isShort && pace.perDay == .zero && pace.available == -cash(100))
    }

    @Test func splitServesTheNearestDayFirstAndKeepsHalf() throws {
        let soon = shoes(price: 120, on: day(2027, 1, 12)), later = shoes(price: 300, on: day(2027, 3, 20)), someday = shoes(price: 600, on: nil)
        var book = try paid(free: 0, someday, later, soon)
        _ = book.run(through: day(2027, 1, 14), at: now)
        let payday = day(2027, 1, 14)
        #expect(book.recentSalary(today: payday)?.amount == cash(900))
        #expect(book.recentSalary(today: day(2027, 1, 21)) == nil)
        let parts = book.suggestedSplit(today: payday)
        #expect(parts.map(\.plan) == [soon.id, later.id, someday.id])
        #expect(parts.map(\.amount) == [cash(120), cash(100), cash(100)])
        try book.share(parts, day: payday, at: now)
        #expect(book.balances.free == cash(580) && book.balances.setAside == cash(320))
    }

    @Test func aRefusedShareMovesNothing() throws {
        let plan = shoes()
        var book = try paid(free: 100, plan)
        let parts = [SplitPart(plan: plan.id, amount: cash(60)), SplitPart(plan: plan.id, amount: cash(60))]
        #expect(throws: BookProblem.notEnoughFree(cash(40))) { try book.share(parts, day: today, at: now) }
        #expect(book.balances.free == cash(100))
    }
}

@Suite struct LimitAndRecapTests {
    let planner = NoticePlanner(format: MoneyFormat(currency: .dollar, locale: Locale(identifier: "en_US")), settings: NoticeSettings(), calendar: utc)

    @Test func warnsOnceNearAndOnceOver() throws {
        var book = try book(free: 1000)
        book.setLimit(cash(100), for: .fun)
        let titles = try [70, 10, 5, 20, 5].map { amount in
            let move = try book.spend(entry(amount), on: .fun)
            return planner.limitCrossed(by: move, in: book, named: "Fun")?.title
        }
        #expect(titles == [nil, "Close to your limit for Fun", nil, "Over your limit for Fun", nil])
        #expect(book.limitStatus(.fun, in: day(2027, 2, 1))?.spent == .zero)
        book.setLimit(nil, for: .fun)
        #expect(book.limitStatus(.fun, in: today) == nil)
    }

    @Test func recapAddsUpTheMonth() throws {
        let plan = shoes(price: 100)
        var book = try book(free: 1000, plan)
        try book.spend(entry(40, on: day(2027, 1, 6)), on: .fun)
        try book.spend(entry(60, on: day(2027, 1, 7)), on: .groceries)
        try book.setAside(entry(100, on: day(2027, 1, 8)), for: plan.id)
        #expect(book.recap(ofMonthWith: today)?.saved == cash(100))
        try book.buy(plan.id, paying: entry(90, on: day(2027, 1, 9)))
        let recap = try #require(book.recap(ofMonthWith: today))
        #expect(recap.spent == cash(190) && recap.earned == cash(1000) && recap.busiestDay == day(2027, 1, 9))
        #expect(recap.biggest?.amount == cash(90) && recap.bought.map(\.id) == [plan.id] && recap.daysWithoutSpending == 28)
        #expect(book.recap(ofMonthWith: day(2027, 5, 1)) == nil)
    }

    @Test func asksAgainAfterAWeekThenAMonth() throws {
        let plan = shoes(on: nil)
        var book = try book(free: 0, plan)
        #expect(book.plan(plan.id)?.askAgainOn == day(2027, 1, 11))
        try book.keep(plan.id, on: day(2027, 1, 11))
        #expect(book.plan(plan.id)?.askAgainOn == day(2027, 2, 10))
    }
}

@Suite struct ReceiptTests {
    func pieces(_ rows: [(String, String)]) -> [Receipt.Piece] {
        rows.enumerated().flatMap { index, row in
            let y = Double(index) * 0.05
            return [Receipt.Piece(text: row.1, x: 0.8, y: y + 0.004, height: 0.03), Receipt.Piece(text: row.0, x: 0.1, y: y, height: 0.03)]
        }
    }

    @Test func findsTheTotalAndShop() {
        let receipt = Receipt(pieces([("CORNER MARKET", ""), ("Bread", "45.00"), ("Subtotal", "1,145.00"), ("VAT 15%", "171.75"), ("TOTAL", "1,316.75"), ("Cash", "1,500.00"), ("Change", "183.25")]), currency: .birr)
        #expect(receipt == Receipt(total: Money(minor: 131_675), shop: "CORNER MARKET"))
    }

    @Test func prefersTheAmountToPay() {
        let receipt = Receipt(pieces([("Cafe", ""), ("Total", "90.00"), ("Service", "9.00"), ("Grand total", "99.00")]), currency: .birr)
        #expect(receipt.total == cash(99))
    }

    @Test func doesNotGuessWithoutATotal() {
        #expect(Receipt(pieces([("Bread", "45.00"), ("Tel", "0911223344")]), currency: .birr).total == nil)
        #expect(Receipt([], currency: .birr) == Receipt(total: nil, shop: nil))
    }

    @Test(arguments: [("1,234.50", 123_450), ("1.234,50", 123_450), ("1,234", 123_400), ("12.5", 1250), ("Br7.00", 700), ("1.234.567", 123_456_700)])
    func readsBothWaysOfWritingAmounts(text: String, minor: Int) {
        #expect(Receipt.amounts(in: text, currency: .birr) == [Money(minor: minor)])
    }
}

@Suite struct BackupTests {
    func filled() async throws -> (AppState, PhotoFiles, Photo) {
        let files = PhotoFiles(directory: temporaryFolder())
        let photo = try await files.add(Data(repeating: 7, count: 3_000_000), cutout: Data("png".utf8))
        var plan = shoes()
        plan.photos = [photo]
        return (AppState(book: try book(free: 500, plan)), files, photo)
    }

    @Test func comesBackWhole() async throws {
        let (state, files, photo) = try await filled()
        let file = temporaryFolder(), folder = temporaryFolder()
        try BackupFile.write(state, photos: await files.files(for: state.book.photos), to: file)
        #expect(try BackupFile.read(file, photosTo: folder) == state)
        let other = PhotoFiles(directory: temporaryFolder())
        try await other.takeIn(folder)
        #expect(try Data(contentsOf: other.url(for: photo)).count == 3_000_000)
        #expect(try Data(contentsOf: other.cutoutURL(for: photo)) == Data("png".utf8))
    }

    @Test func refusesDamagedAndForeignFiles() async throws {
        let (state, files, _) = try await filled()
        let file = temporaryFolder()
        try BackupFile.write(state, photos: await files.files(for: state.book.photos), to: file)
        let whole = try Data(contentsOf: file)
        for (data, problem) in [(whole.dropLast(10), BackupFile.Problem.damaged), (whole.prefix(18), .damaged), (Data("hello".utf8), .notABackup), (Data(), .notABackup)] {
            try data.write(to: file)
            #expect(throws: problem) { try BackupFile.read(file, photosTo: temporaryFolder()) }
        }
    }

    @Test func aPhotoNameCannotLeaveTheFolder() async throws {
        let (state, _, _) = try await filled()
        let outside = temporaryFolder().appendingPathExtension("jpg")
        try Data("x".utf8).write(to: outside)
        let file = temporaryFolder()
        try BackupFile.write(state, photos: [outside], to: file)
        #expect(throws: BackupFile.Problem.damaged) { try BackupFile.read(file, photosTo: temporaryFolder()) }
    }

    @Test func opensASaveFromTheFirstVersion() async throws {
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(AppState(book: try book(free: 300, shoes())))) as? [String: Any])
        old["version"] = 1
        let folder = temporaryFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: old).write(to: folder.appending(path: "book.json"))
        let loaded = try await StateStore(directory: folder, currency: .birr).load()
        #expect(loaded.origin == .saved && loaded.state.version == AppState.currentVersion)
        #expect(loaded.state.book.balances.free == cash(300) && loaded.state.book.loans.isEmpty && loaded.state.book.limits.isEmpty)
    }
}
