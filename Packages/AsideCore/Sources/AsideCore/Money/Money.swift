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
