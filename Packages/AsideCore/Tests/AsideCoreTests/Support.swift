import Foundation
@testable import AsideCore

let now = Date(timeIntervalSince1970: 1_798_000_000)

func day(_ year: Int, _ month: Int, _ day: Int) -> LocalDay { LocalDay(year: year, month: month, day: day) }
let today = day(2027, 1, 4)

func cash(_ major: Int) -> Money { Money(minor: major * 100) }

func entry(_ major: Int, _ reason: String = "Because", on date: LocalDay = today) -> Entry {
    Entry(cash(major), reason: reason, day: date, at: now)
}

func shoes(price: Int = 120, on date: LocalDay? = day(2027, 2, 1)) -> Plan {
    Plan(name: "Running shoes", price: cash(price), reason: "Old pair is worn out", day: date, createdOn: today)
}

func book(free: Int, _ plans: Plan...) throws -> Book {
    var book = Book(currency: .dollar)
    if free > 0 { try book.earn(entry(free, "Salary")) }
    for plan in plans { try book.add(plan) }
    return book
}

var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}

func temporaryFolder() -> URL { FileManager.default.temporaryDirectory.appending(path: "aside-\(UUID().uuidString)") }
