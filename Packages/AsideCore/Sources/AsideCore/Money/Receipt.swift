import Foundation

/// Finds the total and the shop in text read from a photo of a receipt.
public struct Receipt: Equatable, Sendable {
    public struct Piece: Equatable, Sendable {
        public let text: String
        /// The middle and height of the text, measured from the top of the photo.
        public let y: Double
        public let height: Double
        public let x: Double

        public init(text: String, x: Double, y: Double, height: Double) {
            self.text = text
            self.x = x
            self.y = y
            self.height = height
        }
    }

    public let total: Money?
    public let shop: String?

    private static let best = ["grand total", "total due", "amount due", "balance due", "to pay", "net total"]
    private static let never = ["subtotal", "sub total", "sub-total", "total items", "total qty", "total tax", "total vat", "total discount", "savings", "change", "cash", "tendered"]

    init(total: Money?, shop: String?) {
        self.total = total
        self.shop = shop
    }

    public init(_ pieces: [Piece], currency: Currency) {
        let rows = Self.rows(pieces)
        let amounts = rows.map { row in (row.lowercased(), Self.amounts(in: row, currency: currency)) }
        let allowed = amounts.filter { row in !Self.never.contains { row.0.contains($0) } }
        let strong = allowed.filter { row in Self.best.contains { row.0.contains($0) } }.flatMap(\.1).max()
        let plain = allowed.filter { $0.0.contains("total") }.flatMap(\.1).max()
        total = strong ?? plain
        shop = rows.prefix(4).first { row in
            row.count(where: \.isLetter) >= 3 && row.count(where: \.isNumber) < row.count(where: \.isLetter)
        }?.trimmingCharacters(in: .whitespaces)
    }

    /// The label and its amount are far apart on the paper, so text at the same height is joined again.
    private static func rows(_ pieces: [Piece]) -> [String] {
        var rows: [[Piece]] = []
        for piece in pieces.sorted(by: { $0.y < $1.y }) {
            if let last = rows.last?.first, abs(last.y - piece.y) < min(last.height, piece.height) * 0.6 {
                rows[rows.count - 1].append(piece)
            } else {
                rows.append([piece])
            }
        }
        return rows.map { $0.sorted { $0.x < $1.x }.map(\.text).joined(separator: " ") }
    }

    static func amounts(in row: String, currency: Currency) -> [Money] {
        var found: [Money] = []
        var run = ""
        for character in row + " " {
            if character.isASCII, character.isNumber || character == "." || character == "," { run.append(character); continue }
            if let money = amount(run, currency: currency) { found.append(money) }
            run = ""
        }
        return found
    }

    /// The last mark is a decimal point only if one or two digits follow it: 1,234.50 and 1.234,50 are the same amount.
    private static func amount(_ text: String, currency: Currency) -> Money? {
        let text = text.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
        guard !text.isEmpty else { return nil }
        let isMark = { (character: Character) in character == "." || character == "," }
        let tail = text.lastIndex(where: isMark).map { text[text.index(after: $0)...] }
        let hasCents = tail.map { $0.count == 1 || $0.count == 2 } ?? false
        let whole = hasCents ? text[..<(text.lastIndex(where: isMark) ?? text.endIndex)] : text[...]
        let digits = whole.filter(\.isNumber)
        guard digits.count <= 9, let major = Int(digits) else { return nil }
        let cents = hasCents ? Int(String((tail ?? "").prefix(2)).padding(toLength: 2, withPad: "0", startingAt: 0)) ?? 0 : 0
        return Money(minor: major * currency.minorPerMajor + cents * currency.minorPerMajor / 100)
    }
}
