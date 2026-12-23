import Foundation
import Testing
@testable import AsideCore

@Suite struct MoneyTests {
    @Test(arguments: [("en_US", "USD", 123_450, "$1,234.50"), ("en_US", "USD", 120_000, "$1,200"), ("en_GB", "GBP", 5, "£0.05"), ("en_US", "JPY", 1500, "¥1,500"), ("en_US", "USD", -4_250, "-$42.50")])
    func showsMoney(locale: String, code: String, minor: Int, expected: String) throws {
        let format = MoneyFormat(currency: try #require(Currency(code: code)), locale: Locale(identifier: locale))
        #expect(format.string(Money(minor: minor)) == expected)
    }

    @Test func putsTheSymbolWhereTheRegionWantsIt() throws {
        let format = MoneyFormat(currency: try #require(Currency(code: "eur")), locale: Locale(identifier: "de_DE"))
        #expect(format.string(Money(minor: 123_450)).replacingOccurrences(of: "\u{a0}", with: " ") == "1.234,50 €")
        #expect(format.string(Money(minor: 1200), cents: .always).hasPrefix("12,00"))
    }

    @Test func refusesCodesThatAreNotCurrencies() {
        #expect(Currency(code: "US") == nil)
        #expect(Currency(code: "U$D") == nil)
        #expect(Currency(code: "kwd")?.fractionDigits == 3)
    }

    func press(_ keys: String, on pad: inout AmountEntry) -> [Bool] {
        keys.map { key in
            switch key {
            case ".": pad.point()
            case "<": pad.delete()
            default: pad.type(key.wholeNumberValue ?? -1)
            }
        }
    }

    @Test func typesAnAmount() {
        var pad = AmountEntry(currency: .dollar)
        #expect(press("012.5", on: &pad) == [false, true, true, true, true])
        #expect(pad.money == Money(minor: 1250))
        #expect(press(".09", on: &pad) == [false, true, false])
        #expect(pad.money == Money(minor: 1250))
        #expect(press("<<<<<<", on: &pad) == [true, true, true, true, true, false])
        #expect(pad.isEmpty)
    }

    @Test func typesCurrenciesWithoutCents() throws {
        var pad = AmountEntry(currency: try #require(Currency(code: "JPY")))
        #expect(press("7.", on: &pad) == [true, false])
        #expect(pad.money == Money(minor: 7))
    }

    @Test(arguments: [0, 5, 50, 1205, 1250, 99_999, 120_000])
    func opensAnExistingAmount(minor: Int) {
        #expect(AmountEntry(Money(minor: minor), currency: .dollar).money == Money(minor: minor))
    }

    @Test(arguments: [(65, 1), (120, 1), (240, 2), (900, 5), (1500, 10), (48_000, 200)])
    func dragsInRoundSteps(price: Int, step: Int) {
        #expect(Currency.dollar.notch(for: cash(price)) == cash(step))
    }
}
