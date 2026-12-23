import Foundation
import Testing
@testable import AsideCore

@Suite struct SalaryAndRatesTests {
    let answer = Data(#"{"result":"success","time_last_update_unix":1797984151,"base_code":"USD","rates":{"USD":1,"ETB":160,"EUR":0.8,"JPY":150,"XXX":0}}"#.utf8)

    @Test func birrIsWrittenShort() {
        let format = MoneyFormat(currency: .birr, locale: Locale(identifier: "en_US"))
        #expect(format.string(Money(minor: 123_450)).replacingOccurrences(of: "\u{a0}", with: " ") == "Br 1,234.50")
    }

    @Test func convertsBetweenAnyTwoCurrencies() throws {
        let rates = try Rates(response: answer)
        let euro = try #require(Currency(code: "EUR"))
        let yen = try #require(Currency(code: "JPY"))
        #expect(rates.convert(cash(20), from: .dollar, to: .birr) == cash(3200))
        #expect(rates.convert(cash(1600), from: .birr, to: euro) == cash(8))
        #expect(rates.convert(cash(2), from: .dollar, to: yen) == Money(minor: 300))
        #expect(rates.convert(cash(5), from: .birr, to: .birr) == cash(5))
        #expect(rates.convert(cash(5), from: .birr, to: try #require(Currency(code: "XXX"))) == nil)
        #expect(rates.convert(cash(5), from: .birr, to: try #require(Currency(code: "GBP"))) == nil)
    }

    @Test func refusesAnAnswerWithoutRates() {
        #expect(throws: (any Error).self) { try Rates(response: Data(#"{"result":"error"}"#.utf8)) }
        #expect(throws: (any Error).self) { try Rates(response: Data("<html>".utf8)) }
    }

    @Test(arguments: [(day(2027, 1, 4), 4, day(2027, 1, 4)), (day(2027, 1, 4), 3, day(2027, 2, 3)), (day(2027, 2, 5), 31, day(2027, 2, 28)), (day(2027, 12, 30), 25, day(2028, 1, 25))])
    func findsTheNextPayDay(from: LocalDay, dayOfMonth: Int, expected: LocalDay) {
        #expect(from.next(dayOfMonth: dayOfMonth) == expected)
    }

    @Test func salaryArrivesOnceAMonthAndCanChange() throws {
        var book = try book(free: 0)
        try book.setSalary(cash(900), reason: "Salary", dayOfMonth: 25, after: day(2027, 1, 4))
        _ = book.run(through: day(2027, 2, 26), at: now)
        #expect(book.balances.free == cash(1800))
        try book.setSalary(cash(1000), reason: "Salary", dayOfMonth: 1, after: day(2027, 2, 26))
        #expect(book.schedules.count == 1)
        _ = book.run(through: day(2027, 3, 26), at: now)
        #expect(book.balances.free == cash(2800))
        let salary = try #require(book.salary)
        try book.removeSchedule(salary.id)
        #expect(book.salary == nil)
    }

    @Test func aSalaryOnThe31stReturnsToThe31st() throws {
        var book = try book(free: 0)
        try book.setSalary(cash(900), reason: "Salary", dayOfMonth: 31, after: day(2027, 2, 10))
        #expect(book.salary?.nextDay == day(2027, 2, 28))
        _ = book.run(through: day(2027, 2, 28), at: now)
        #expect(book.salary?.nextDay == day(2027, 3, 31))
    }

    @Test func aSalarySetOnPayDayStartsNextMonth() throws {
        var book = try book(free: 900)
        try book.setSalary(cash(900), reason: "Salary", dayOfMonth: 25, after: day(2027, 1, 25))
        _ = book.run(through: day(2027, 1, 25), at: now)
        #expect(book.balances.free == cash(900))
        #expect(book.salary?.nextDay == day(2027, 2, 25))
    }

    @Test func aRefusedSalaryKeepsTheOldOne() throws {
        var book = try book(free: 0)
        try book.setSalary(cash(900), reason: "Salary", dayOfMonth: 5, after: today)
        #expect(throws: BookProblem.amountMissing) { try book.setSalary(.zero, reason: "Salary", dayOfMonth: 5, after: today) }
        #expect(book.salary?.amount == cash(900))
    }

    @Test func remembersWhatWasTypedInAnotherCurrency() throws {
        var book = try book(free: 5000)
        var lunch = entry(3200, "Lunch")
        lunch.original = Original(amount: cash(20), currency: .dollar)
        let move = try book.spend(lunch, on: .eatingOut)
        #expect(move.original?.amount == cash(20))
        #expect(book.balances.free == cash(1800))
    }

    @Test func opensABookSavedBeforeSalariesExisted() throws {
        let state = AppState(book: try book(free: 300, shoes()))
        let data = try JSONEncoder().encode(state)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(!text.contains("salaryID") && !text.contains("original"))
        #expect(try JSONDecoder().decode(AppState.self, from: data) == state)
    }
}
