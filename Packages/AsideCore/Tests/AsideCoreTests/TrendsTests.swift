import Testing
@testable import AsideCore

@Suite struct TrendsTests {
    @Test func needsSomethingThatMoved() throws { #expect(Book(currency: .dollar).trends(months: 3, through: today) == nil) }

    @Test func addsUpEveryMonthAndEndsOnTheBalance() throws {
        var book = Book(currency: .dollar)
        let tent = shoes(price: 50)
        try book.earn(entry(1000, "Salary", on: day(2026, 10, 30)))
        try book.spend(entry(100, "Corner Shop", on: day(2026, 11, 2)), on: .groceries)
        try book.spend(entry(40, "corner shop", on: day(2027, 1, 1)), on: .groceries)
        try book.spend(entry(60, "Cinema", on: day(2027, 1, 4)), on: .fun)
        try book.add(tent)
        try book.setAside(entry(50), for: tent.id)

        let all = try #require(book.trends(months: nil, through: today))
        #expect(all.first == day(2026, 10, 30) && all.balance.first?.total == cash(1000) && all.balance.last?.total == cash(800))
        #expect(all.balance.last?.day == today && all.balance.count == 67)
        #expect(all.months.map(\.first.month) == [10, 11, 12, 1])
        #expect(all.months.map(\.earned) == [cash(1000), .zero, .zero, .zero] && all.months.map(\.spent) == [.zero, cash(100), .zero, cash(100)])

        let recent = try #require(book.trends(months: 2, through: today))
        #expect(recent.first == day(2026, 12, 1) && recent.balance.first?.total == cash(900))
    }

    @Test func splitsSpendingByMonth() throws {
        var book = Book(currency: .dollar)
        #expect(book.spendingMonths(through: today).isEmpty)
        try book.earn(entry(1000, "Salary", on: day(2026, 9, 30)))
        try book.spend(entry(100, "Corner Shop", on: day(2026, 11, 2)), on: .groceries)
        try book.spend(entry(40, "corner shop", on: day(2026, 11, 30)), on: .gifts)
        try book.spend(entry(60, "Cinema", on: day(2027, 1, 4)), on: .fun)
        let months = book.spendingMonths(through: today)
        #expect(months.map(\.first) == [day(2026, 11, 1), day(2026, 12, 1), day(2027, 1, 1)])
        #expect(months.map(\.spending.total) == [cash(140), .zero, cash(60)])
        #expect(months[0].spending == book.spending(from: day(2026, 11, 1), through: day(2026, 11, 30)))
        #expect(months[0].places == [SpendingMonth.Place(name: "Corner Shop", amount: cash(140), count: 2, category: .gifts)] && months[1].places.isEmpty)
    }

    @Test func comparesTheMonthWithTheOneBefore() throws {
        var book = Book(currency: .dollar)
        try book.earn(entry(1000, "Salary", on: day(2027, 2, 1)))
        for (amount, date) in [(10, day(2027, 1, 31)), (30, day(2027, 2, 2)), (5, day(2027, 2, 28)), (7, day(2027, 3, 1)), (8, day(2027, 3, 30))] { try book.spend(entry(amount, on: date), on: .fun) }
        try book.correctFree(to: entry(1, on: day(2027, 3, 30)))
        let line = book.monthLine(today: day(2027, 3, 30))
        #expect(line.now.count == 30 && line.now.first == cash(7) && line.spent == cash(15))
        #expect(line.before.count == 28 && line.before(onDay: 1) == .zero && line.before(onDay: 2) == cash(30) && line.before(onDay: 30) == cash(35))
        #expect(book.latest(2, through: day(2027, 3, 30)).map(\.amount) == [cash(8), cash(7)])
        #expect(book.latest(9, through: day(2027, 3, 29)).first?.amount == cash(7))
        #expect(Book(currency: .dollar).monthLine(today: today).now == [.zero, .zero, .zero, .zero])
    }

    @Test func aLongTimeStaysLight() throws {
        var book = Book(currency: .dollar)
        try book.earn(entry(500, "Salary", on: day(2020, 1, 1)))
        try book.spend(entry(100, "Rent", on: day(2023, 5, 5)), on: .home)
        let all = try #require(book.trends(months: nil, through: today))
        #expect(all.balance.count <= 125 && all.balance.last?.total == cash(400) && all.months.count == 85)
        #expect(all.balance.map(\.day) == all.balance.map(\.day).sorted())
    }
}
