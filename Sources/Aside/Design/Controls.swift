import AsideCore
import SwiftUI

struct BigMoney: View {
    @Environment(AppModel.self) private var model
    let money: Money
    var size: CGFloat = 88
    var currency: AsideCore.Currency?

    var body: some View {
        Text(model.text(money, in: currency))
            .font(.host(size, like: .largeTitle))
            .tracking(-size * 0.028)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .contentTransition(.numericText(value: Double(money.minor)))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

struct MainButton: ButtonStyle {
    var isSoft = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.strong17)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 58)
            .foregroundStyle(isSoft ? Color.ink : Color.ground)
            .background(isSoft ? Color.soft : Color.ink, in: .capsule)
            .opacity(isEnabled ? 1 : 0.35)
            .modifier(Pressed(isDown: configuration.isPressed))
    }
}

struct RoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.ground)
                .frame(width: 58, height: 58)
                .background(Color.ink, in: .circle)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(Pressed(isDown: configuration.isPressed))
    }
}

private struct Pressed: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isDown: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(isDown && !reduceMotion ? 0.95 : 1)
            .opacity(isDown && reduceMotion ? 0.7 : 1)
            .animation(.spring(duration: 0.28, bounce: 0.3), value: isDown)
    }
}

struct Chip: View {
    let text: String
    let isOn: Bool

    var body: some View {
        Text(text)
            .font(.host(16, .medium))
            .padding(.horizontal, 15)
            .frame(minHeight: 44)
            .foregroundStyle(isOn ? Color.ground : Color.ink)
            .background(isOn ? Color.ink : Color.soft, in: .capsule)
    }
}

struct FactRow<Value: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let value: Value

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let note { Text(note).font(.small14).foregroundStyle(Color.quiet) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            value.multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
    }
}

extension FactRow where Value == Text {
    init(_ title: String, note: String? = nil, value: String) {
        self.init(title: title, note: note) { Text(value) }
    }
}

struct AmountPad: View {
    @Environment(AppModel.self) private var model
    @Binding var entry: AmountEntry

    private let rows: [[String]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [".", "0", "delete"]]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 0) { ForEach(row, id: \.self) { key in button(key) } }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private func button(_ key: String) -> some View {
        let isHidden = key == "." && entry.currency.fractionDigits == 0
        Button { press(key) } label: {
            Group {
                if key == "delete" { Image(systemName: "delete.left").font(.system(size: 22)) } else { Text(key == "." ? separator : key) }
            }
            .font(.host(28))
            .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 60)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .opacity(isHidden ? 0 : 1)
        .disabled(isHidden)
        .accessibilityLabel(key == "delete" ? "Delete" : key == "." ? "Decimal point" : key)
    }

    private var separator: String { Locale.current.decimalSeparator ?? "." }

    private func press(_ key: String) {
        var next = entry
        let worked: Bool
        switch key {
        case "delete": worked = next.delete()
        case ".": worked = next.point()
        default: worked = Int(key).map { next.type($0) } ?? false
        }
        guard worked else { return model.feel.refuse() }
        withAnimation(.snappy(duration: 0.25)) { entry = next }
        model.feel.tick()
    }
}

/// Asks for one amount, with an optional ceiling.
struct AmountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    let title: String
    let note: String
    let action: String
    var most: Money?
    let takesAnyCurrency: Bool
    let onDone: (Money) -> Void
    @State private var pad: AmountEntry

    init(title: String, note: String, action: String, start: Money, most: Money? = nil, currency: Currency, takesAnyCurrency: Bool = false, onDone: @escaping (Money) -> Void) {
        self.title = title
        self.note = note
        self.action = action
        self.most = most
        self.takesAnyCurrency = takesAnyCurrency
        self.onDone = onDone
        _pad = State(initialValue: AmountEntry(start, currency: currency))
    }

    private var isTooMuch: Bool { most.map { pad.money > $0 } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.title28)
            Text(isTooMuch ? "The most you can choose is \(model.text(most ?? .zero))." : note)
                .foregroundStyle(isTooMuch ? Color.ink : Color.quiet).padding(.top, 6)
            Spacer(minLength: 8)
            BigMoney(money: pad.money, size: 76, currency: pad.currency)
            if takesAnyCurrency { CurrencyChoice(pad: $pad).padding(.top, 10) }
            Spacer(minLength: 8)
            AmountPad(entry: $pad)
            Button(action) {
                guard let money = model.inBook(pad) else { return model.feel.refuse() }
                onDone(money)
                dismiss()
            }
            .buttonStyle(MainButton())
            .disabled(isTooMuch || model.inBook(pad) == nil)
            .padding(.top, 10)
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 8)
        .sheetLook()
        .presentationDetents([.large])
    }
}

extension View {
    /// Sheets do not inherit the text and colour set on the root view.
    func sheetLook() -> some View {
        self.font(.body17)
            .foregroundStyle(Color.ink)
            .tint(Color.ink)
            .presentationBackground(Color.ground)
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(36)
    }

    func screenLook() -> some View {
        self.font(.body17)
            .foregroundStyle(Color.ink)
            .background(Color.ground.ignoresSafeArea())
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
    }
}
