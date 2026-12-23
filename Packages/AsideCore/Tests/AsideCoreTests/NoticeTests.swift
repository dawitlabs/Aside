import Foundation
import Testing
@testable import AsideCore

@Suite struct NoticeTests {
    let planner = NoticePlanner(
        format: MoneyFormat(currency: .dollar, locale: Locale(identifier: "en_US")), settings: NoticeSettings(), calendar: utc
    )
    let morning = today.date(hour: 8, in: utc)

    @Test func saysMoneyLeftTheBalance() throws {
        let plan = shoes()
        var book = try book(free: 500, plan)
        let move = try book.setAside(entry(80), for: plan.id)
        let notice = try #require(planner.now(move, in: book))
        #expect(notice.title == "$80 left your balance")
        #expect(notice.body == "Set aside for Running shoes. $420 is free.")
        #expect(notice.at == nil && notice.plan == plan.id)
    }

    @Test func futureAmountsMatchWhatReallyHappens() throws {
        let plan = shoes(on: nil)
        var book = try book(free: 60, plan)
        try book.add(Schedule(kind: .topUp(plan: plan.id), amount: cash(25), reason: "", cadence: .weekly, start: today))
        let notices = planner.upcoming(book, after: morning)
        #expect(notices.filter { !$0.id.hasPrefix("ask") }.prefix(3).map(\.body) == [
            "Set aside for Running shoes. $35 is free.",
            "Set aside for Running shoes. $10 is free.",
            "$25 was due, but only $10 is free.",
        ])
        _ = book.run(through: day(2027, 1, 11), at: now)
        #expect(book.balances.free == cash(10))
    }

    @Test func remindsTheDayBeforeAndOnTheDay() throws {
        let plan = shoes(price: 100)
        var book = try book(free: 500, plan)
        try book.setAside(entry(40), for: plan.id)
        let notices = planner.upcoming(book, after: morning)
        #expect(notices.map(\.title) == ["Still want Running shoes?", "Running shoes is tomorrow", "Running shoes is today"])
        #expect(notices.last?.body == "$40 of $100 is set aside. Buy it, or put the money back.")
        #expect(notices.last?.at == day(2027, 2, 1).date(hour: 9, in: utc))
    }

    @Test func aMoveIsAnnouncedOnce() throws {
        let plan = shoes(on: nil)
        var book = try book(free: 500, plan)
        try book.add(Schedule(kind: .topUp(plan: plan.id), amount: cash(5), reason: "", cadence: .weekly, start: today))
        var early = book
        let atEight = early.run(through: today, at: morning)
        #expect(planner.now(atEight, in: early, at: morning).count == 1)
        #expect(planner.upcoming(early, after: morning).first?.at == day(2027, 1, 11).date(hour: 9, in: utc))
        let atTen = book.run(through: today, at: now)
        #expect(planner.now(atTen, in: book, at: today.date(hour: 10, in: utc)).isEmpty)
    }

    @Test func staysUnderTheSystemLimitAndCanBeOff() throws {
        var book = try book(free: 5000)
        for _ in 0..<12 {
            try book.add(Schedule(kind: .expense(.bills), amount: cash(1), reason: "Bill", cadence: .weekly, start: today))
        }
        let notices = planner.upcoming(book, after: morning)
        #expect(notices.count == 60)
        #expect(Set(notices.map(\.id)).count == 60)
        var off = NoticeSettings()
        off.isOn = false
        #expect(NoticePlanner(format: planner.format, settings: off, calendar: utc).upcoming(book, after: morning).isEmpty)
    }
}
