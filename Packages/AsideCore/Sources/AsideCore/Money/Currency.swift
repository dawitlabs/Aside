import Foundation

public struct Currency: Hashable, Sendable {
    public let code: String

    public init?(code: String) {
        let upper = code.uppercased()
        guard upper.utf8.count == 3, upper.utf8.allSatisfy({ (65...90).contains($0) }) else { return nil }
        self.code = upper
    }

    public static let birr = Currency(known: "ETB")
    public static let dollar = Currency(known: "USD")

    public var fractionDigits: Int {
        if Self.withoutMinorUnit.contains(code) { return 0 }
        return Self.withThousandths.contains(code) ? 3 : 2
    }

    public var minorPerMajor: Int { [1, 10, 100, 1000][fractionDigits] }

    private init(known code: String) { self.code = code }

    private static let withoutMinorUnit: Set<String> = [
        "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "VND", "VUV", "XAF", "XOF", "XPF",
    ]
    private static let withThousandths: Set<String> = ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]
}

extension Currency: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let code = try container.decode(String.self)
        guard let currency = Currency(code: code) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a currency code")
        }
        self = currency
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(code)
    }
}

public struct MoneyFormat: Equatable, Sendable {
    public enum Cents: Sendable { case always, whenNeeded }

    public let currency: Currency
    public let locale: Locale

    public init(currency: Currency, locale: Locale) {
        self.currency = currency
        self.locale = locale
    }

    /// Most regions have no short sign for birr and would print the code ETB, so it is written Br.
    public func string(_ money: Money, cents: Cents = .whenNeeded) -> String {
        let perMajor = currency.minorPerMajor
        let isWhole = money.minor.isMultiple(of: perMajor)
        let digits = cents == .whenNeeded && isWhole ? 0 : currency.fractionDigits
        let value = Decimal(money.minor) / Decimal(perMajor)
        let style = Decimal.FormatStyle.Currency(code: currency.code, locale: locale)
        let text = value.formatted(style.presentation(.narrow).precision(.fractionLength(digits)))
        return currency == .birr ? text.replacingOccurrences(of: "ETB", with: "Br") : text
    }
}
