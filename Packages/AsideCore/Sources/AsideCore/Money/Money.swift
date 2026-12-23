import Foundation

public struct Money: Hashable, Comparable, Sendable {
    public var minor: Int

    public init(minor: Int) { self.minor = minor }

    public static let zero = Money(minor: 0)

    public static func < (lhs: Money, rhs: Money) -> Bool { lhs.minor < rhs.minor }
    public static func + (lhs: Money, rhs: Money) -> Money { Money(minor: lhs.minor + rhs.minor) }
    public static func - (lhs: Money, rhs: Money) -> Money { Money(minor: lhs.minor - rhs.minor) }
    public static prefix func - (money: Money) -> Money { Money(minor: -money.minor) }
    public static func += (lhs: inout Money, rhs: Money) { lhs.minor += rhs.minor }
    public static func -= (lhs: inout Money, rhs: Money) { lhs.minor -= rhs.minor }
}

extension Money: Codable {
    public init(from decoder: any Decoder) throws {
        minor = try decoder.singleValueContainer().decode(Int.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(minor)
    }
}

extension Sequence where Element == Money {
    public func total() -> Money { reduce(.zero, +) }
}

extension Currency {
    /// How far one notch of a drag moves the money: about a hundredth of the price, as a round 1, 2 or 5.
    public func notch(for price: Money) -> Money {
        let target = max(price.minor / 100, minorPerMajor)
        var size = minorPerMajor
        while size * 10 <= target { size *= 10 }
        let step = [5, 2, 1].first { size * $0 <= target } ?? 1
        return Money(minor: size * step)
    }
}
