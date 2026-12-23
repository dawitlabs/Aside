import Foundation
import Testing
@testable import AsideCore

@Suite struct ScheduleTests {
    func topUp(_ plan: Plan, _ amount: Int, _ cadence: Cadence = .weekly, from start: LocalDay = today) -> Schedule {
        Schedule(kind: .topUp(plan: plan.id), amount: cash(amount), reason: "", cadence: cadence, start: start)
    }

    @Test func returnsToTheThirtyFirstAfterAShortMonth() {
        let start = day(2027, 1, 31)
        let days = (0..<4).map { Cadence.monthly.day($0, from: start) }
        #expect(days == [start, day(2027, 2, 28), day(2027, 3, 31), day(2027, 4, 30)])
    }

    @Test func catchesUpOnceInDateOrder() throws {
        let plan = shoes()
        var book = try book(free: 100, plan)
        try book.add(topUp(plan, 25))
        let results = book.run(through: day(2027, 1, 20), at: now)
        #expect(results.map(\.day) == [day(2027, 1, 4), day(2027, 1, 11), day(2027, 1, 18)])
        #expect(book.balances.setAside(for: plan.id) == cash(75))
        #expect(book.run(through: day(2027, 1, 20), at: now).isEmpty)
    }

    @Test func paydayComesBeforeBillsAndBillsBeforePlans() throws {
        let plan = shoes()
        var book = try book(free: 0, plan)
        try book.add(topUp(plan, 50, .monthly))
        try book.add(Schedule(kind: .expense(.home), amount: cash(900), reason: "Rent", cadence: .monthly, start: today))
        try book.add(Schedule(kind: .income, amount: cash(940), reason: "Salary", cadence: .monthly, start: today))
        let results = book.run(through: today, at: now)
        #expect(book.balances.free == cash(40))
        #expect(results.last == .short(plan: plan.id, needed: cash(50), free: cash(40), day: today))
    }

    @Test func theLastTopUpIsOnlyWhatIsStillNeeded() throws {
        let plan = shoes(price: 60)
        var book = try book(free: 500, plan)
        try book.add(topUp(plan, 25))
        _ = book.run(through: day(2027, 3, 1), at: now)
        #expect(book.balances.setAside(for: plan.id) == cash(60))
        #expect(book.moves(of: plan.id).map(\.amount) == [cash(25), cash(25), cash(10)])
    }

    @Test func aPauseIsNotCaughtUp() throws {
        let plan = shoes()
        var book = try book(free: 500, plan)
        let schedule = topUp(plan, 10)
        try book.add(schedule)
        try book.pause(schedule.id)
        #expect(book.run(through: day(2027, 1, 30), at: now).isEmpty)
        try book.resume(schedule.id, from: day(2027, 1, 30))
        #expect(book.schedules.first?.nextDay == day(2027, 2, 1))
    }

    @Test func suggestsAnAmountThatFinishesInTime() throws {
        let plan = shoes()
        var book = try book(free: 500, plan)
        try book.setAside(entry(20), for: plan.id)
        let suggested = try #require(book.suggestedTopUp(for: plan, every: .weekly, from: today))
        #expect(suggested == cash(20))
        try book.add(topUp(plan, 20))
        let outlook = book.outlook(for: plan, today: today)
        #expect(outlook.readyOn == day(2027, 2, 1))
        #expect(outlook.missingOnDay == .zero)
        #expect(outlook.daysLeft == 28)
    }

    @Test func saysHowMuchWillBeMissing() throws {
        let plan = shoes()
        var book = try book(free: 500, plan)
        #expect(book.outlook(for: plan, today: today).missingOnDay == cash(120))
        #expect(book.outlook(for: plan, today: today).readyOn == nil)
        try book.add(topUp(plan, 10))
        let outlook = book.outlook(for: plan, today: today)
        #expect(outlook.missingOnDay == cash(70))
        #expect(outlook.readyOn == day(2027, 3, 22))
    }
}
