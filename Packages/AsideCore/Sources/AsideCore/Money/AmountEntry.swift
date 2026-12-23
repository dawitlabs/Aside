/// What a person has typed on the amount pad. Every key answers whether it did anything, so a refused key can feel different.
public struct AmountEntry: Equatable, Sendable {
    public private(set) var whole = ""
    public private(set) var fraction: String?
    public let currency: Currency

    private static let longestWhole = 9

    public init(currency: Currency) { self.currency = currency }

    public init(_ money: Money, currency: Currency) {
        self.currency = currency
        let amount = max(money.minor, 0)
        let perMajor = currency.minorPerMajor
        whole = amount / perMajor == 0 ? "" : String(amount / perMajor)
        let rest = amount % perMajor
        guard rest > 0 else { return }
        let digits = String(rest)
        fraction = String(repeating: "0", count: currency.fractionDigits - digits.count) + digits
    }

    public var isEmpty: Bool { whole.isEmpty && fraction == nil }

    public var money: Money {
        let digits = currency.fractionDigits
        let typed = fraction ?? ""
        let padded = typed + String(repeating: "0", count: digits - typed.count)
        return Money(minor: (Int(whole) ?? 0) * currency.minorPerMajor + (Int(padded) ?? 0))
    }

    public mutating func type(_ digit: Int) -> Bool {
        guard (0...9).contains(digit) else { return false }
        if let typed = fraction {
            guard typed.count < currency.fractionDigits else { return false }
            fraction = typed + String(digit)
            return true
        }
        guard whole.count < Self.longestWhole, !(whole.isEmpty && digit == 0) else { return false }
        whole += String(digit)
        return true
    }

    public mutating func point() -> Bool {
        guard fraction == nil, currency.fractionDigits > 0 else { return false }
        fraction = ""
        return true
    }

    public mutating func delete() -> Bool {
        if let typed = fraction {
            fraction = typed.isEmpty ? nil : String(typed.dropLast())
            return true
        }
        guard !whole.isEmpty else { return false }
        whole.removeLast()
        return true
    }
}
