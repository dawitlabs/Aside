import AsideCore
import SwiftUI

/// The colour of a category or a bank: a calm ground, and a bright one for what is chosen.
struct Tone {
    let ground: Color
    let bright: Color

    /// Reads well on every bright colour, by day and by night.
    static let onBright = Color(light: 0x161718, dark: 0x161718)

    private init(_ light: UInt32, _ dark: UInt32, _ bright: UInt32) {
        ground = Color(light: light, dark: dark)
        self.bright = Color(light: bright, dark: bright)
    }

    static let blue = Tone(0xBCD5F5, 0x17355B, 0x338CED)
    static let orange = Tone(0xF6CBB2, 0x5A2A12, 0xE76624)
    static let aqua = Tone(0xB4DCCD, 0x0F4537, 0x00A888)
    static let yellow = Tone(0xF0D9A2, 0x4F3A0C, 0xD28E05)
    static let magenta = Tone(0xF3C6D8, 0x571E38, 0xE24D8B)
    static let green = Tone(0xBFDDBE, 0x174620, 0x0AAC23)
    static let red = Tone(0xF5C4C2, 0x5B2222, 0xEB6263)
    static let violet = Tone(0xD0C9F5, 0x33296B, 0x9887EF)
    static let grey = Tone(0xC3C5CA, 0x44474D, 0xA4A7AB)

    private static let banks = [blue, yellow, aqua, magenta, violet, orange, green, red]

    static func bank(_ place: Int) -> Tone { banks[place % banks.count] }
}

extension AsideCore.Category {
    /// There are more categories than colours that stay easy to tell apart, so the rarest are grey.
    var tone: Tone {
        switch self {
        case .groceries: .blue
        case .eatingOut: .orange
        case .home: .aqua
        case .transport: .yellow
        case .bills: .magenta
        case .fun: .green
        case .health: .red
        case .other: .violet
        case .clothes, .gifts: .grey
        }
    }
}

extension Spending.Group {
    var tone: Tone {
        switch self {
        case .category(let category): category.tone
        case .plans: .grey
        }
    }

    var symbol: String {
        switch self {
        case .category(let category): category.symbol
        case .plans: "checkmark.seal"
        }
    }
}

struct IconTile: View {
    let symbol: String
    var fill = Color.soft

    var body: some View {
        Image(systemName: symbol).font(.system(size: 18)).frame(width: 44, height: 44).background(fill, in: .rect(cornerRadius: 15)).accessibilityHidden(true)
    }
}
