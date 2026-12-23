import Foundation

/// What one unit of a base currency buys in every other currency, on one day.
public struct Rates: Codable, Equatable, Sendable {
    public let updatedAt: Date
    private let perBase: [String: Double]

    /// Reads the answer of open.er-api.com.
    public init(response: Data) throws {
        struct Response: Decodable {
            let result: String
            let time_last_update_unix: TimeInterval
            let base_code: String
            let rates: [String: Double]
        }
        let answer = try JSONDecoder().decode(Response.self, from: response)
        let usable = answer.rates.filter { $0.value.isFinite && $0.value > 0 }
        guard answer.result == "success", usable[answer.base_code] != nil else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "No usable rates"))
        }
        updatedAt = Date(timeIntervalSince1970: answer.time_last_update_unix)
        perBase = usable
    }

    public func has(_ currency: Currency) -> Bool { perBase[currency.code] != nil }

    /// How much one unit of `from` is worth in `to`.
    public func rate(from: Currency, to: Currency) -> Double? {
        guard let start = perBase[from.code], let end = perBase[to.code] else { return nil }
        return end / start
    }

    /// Rounded to the smallest unit of the new currency. Nil without a rate, or if the result is too large to be real money.
    public func convert(_ money: Money, from: Currency, to: Currency) -> Money? {
        guard from != to else { return money }
        guard let rate = rate(from: from, to: to) else { return nil }
        let result = Double(money.minor) / Double(from.minorPerMajor) * rate * Double(to.minorPerMajor)
        guard abs(result) < 1e15 else { return nil }
        return Money(minor: Int(result.rounded()))
    }
}
