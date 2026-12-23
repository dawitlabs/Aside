import Foundation
import Testing
@testable import AsideCore

@Suite struct BookTests {
    @Test func settingAsideMovesMoneyWithoutSpendingIt() throws {
        let plan = shoes()
        var book = try book(free: 500, plan)
        let move = try book.setAside(entry(80, ""), for: plan.id)
        #expect(book.balances.free == cash(420))
        #expect(book.balances.setAside(for: plan.id) == cash(80))
        #expect(book.balances.total == cash(500))
        #expect(move.reason == "Old pair is worn out")
        #expect(book.spending(from: today, through: today).total == .zero)
    }

    @Test func refusesMoreThanIsFreeOrNeeded() throws {
        let plan = shoes()
        var book = try book(free: 50, plan)
        #expect(throws: BookProblem.notEnoughFree(cash(50))) { try book.setAside(entry(60), for: plan.id) }
        #expect(throws: BookProblem.moreThanNeeded(cash(120))) { try book.setAside(entry(121), for: plan.id) }
        #expect(throws: BookProblem.moreThanSetAside(.zero)) { try book.putBack(entry(1), from: plan.id) }
        #expect(book.moves.count == 1)
    }

    @Test func everyMoveNeedsAnAmountAndAReason() throws {
        var book = try book(free: 100)
        #expect(throws: BookProblem.reasonMissing) { try book.spend(entry(5, "  "), on: .groceries) }
        #expect(throws: BookProblem.amountMissing) { try book.spend(entry(0), on: .groceries) }
        #expect(throws: BookProblem.reasonMissing) {
            try book.add(Plan(name: "Bike", price: cash(5), reason: "", createdOn: today))
        }
        #expect(throws: BookProblem.nameMissing) {
            try book.add(Plan(name: " ", price: cash(5), reason: "Commute", createdOn: today))
        }
    }

    @Test(arguments: [(100, 100, 400), (90, 100, 410), (130, 100, 370), (60, 0, 440)])
    func buyingPaysFromTheSetAsideMoneyFirst(paid: Int, held: Int, free: Int) throws {
        let plan = shoes()
        var book = try book(free: 500, plan)
        if held > 0 { try book.setAside(entry(held), for: plan.id) }
        try book.buy(plan.id, paying: entry(paid))
        #expect(book.balances.free == cash(free))
        #expect(book.balances.setAside == .zero)
        #expect(book.plan(plan.id)?.status == .bought(today))
        #expect(book.spending(from: today, through: today).shares == [.init(group: .plans, amount: cash(paid))])
        #expect(throws: BookProblem.planClosed) { try book.buy(plan.id, paying: entry(1)) }
    }

    @Test func lettingGoReturnsEverythingAndStopsTopUps() throws {
        let plan = shoes()
        var book = try book(free: 500, plan)
        try book.setAside(entry(70), for: plan.id)
        try book.add(Schedule(kind: .topUp(plan: plan.id), amount: cash(10), reason: "", cadence: .weekly, start: today))
        try book.letGo(plan.id, day: today, at: now)
        #expect(book.balances.free == cash(500))
        #expect(book.schedules.isEmpty)
        #expect(book.plan(plan.id)?.status == .letGo(today))
    }

    @Test func spendingMayGoBelowZeroAndACorrectionFixesIt() throws {
        var book = try book(free: 20)
        try book.spend(entry(50), on: .bills)
        #expect(book.balances.free == cash(-30))
        try book.correctFree(to: entry(15, "Counted my cash"))
        #expect(book.balances.free == cash(15))
        #expect(try book.correctFree(to: entry(15)) == nil)
    }

    @Test func onlyPlainEntriesCanBeEditedOrRemoved() throws {
        let plan = shoes()
        var book = try book(free: 500, plan)
        let lunch = try book.spend(entry(12, "Lunch"), on: .other)
        let aside = try book.setAside(entry(10), for: plan.id)
        try book.change(lunch.id, to: entry(14, "Lunch with Sam"), category: .eatingOut)
        #expect(book.balances.free == cash(476))
        #expect(book.spending(from: today, through: today).shares.first?.group == .category(.eatingOut))
        try book.remove(lunch.id)
        #expect(book.balances.free == cash(490))
        #expect(throws: BookProblem.moveIsFixed) { try book.remove(aside.id) }
    }

    @Test func currencyIsFixedOnceItsCentsMatter() throws {
        var book = Book(currency: .dollar)
        let yen = try #require(Currency(code: "JPY"))
        let euro = try #require(Currency(code: "EUR"))
        try book.use(yen)
        try book.earn(entry(1))
        #expect(throws: BookProblem.currencyInUse) { try book.use(euro) }
    }

    @Test func noMoneyAppearsOrVanishes() throws {
        var random = SeededRandom(seed: 7)
        for _ in 0..<40 {
            var book = try book(free: 300, shoes(price: 90), shoes(price: 400, on: nil), shoes(price: 25))
            var expected = cash(300)
            for _ in 0..<120 {
                let amount = Int.random(in: 1...80, using: &random)
                let plan = try #require(book.plans.randomElement(using: &random))
                let before = book
                switch Int.random(in: 0..<20, using: &random) {
                case 0..<4: try book.earn(entry(amount)); expected += cash(amount)
                case 4..<8: try book.spend(entry(amount), on: .other); expected -= cash(amount)
                case 8..<14: _ = try? book.setAside(entry(amount), for: plan.id)
                case 14..<18: _ = try? book.putBack(entry(amount), from: plan.id)
                case 18: if (try? book.buy(plan.id, paying: entry(amount))) != nil { expected -= cash(amount) }
                default: _ = try? book.letGo(plan.id, day: today, at: now)
                }
                let balances = book.balances
                try #require(balances.total == expected)
                for plan in book.plans { try #require(balances.setAside(for: plan.id) >= .zero) }
                if balances.setAside > before.balances.setAside { try #require(balances.free >= .zero) }
            }
        }
    }
}

struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
