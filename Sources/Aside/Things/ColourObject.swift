import AsideCore
import SwiftUI

/// Everything below a line that can tilt, like the surface of a liquid.
nonisolated struct SlantFill: Shape {
    var level: Double
    var tilt: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, tilt) }
        set { (level, tilt) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let middle = rect.maxY - rect.height * level
        let swing = rect.height * tilt * min(level, 1 - level) * 4
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: middle + swing))
        path.addLine(to: CGPoint(x: rect.maxX, y: middle - swing))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The thing itself: grey where it is still unpaid, in full colour where the money is set aside.
struct ColourObject: View {
    let name: String
    let picture: Picture?
    let level: Double
    var tilt = 0.0

    var body: some View {
        ZStack {
            art.modifier(Ghost())
            art.mask { SlantFill(level: level, tilt: tilt) }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var art: some View {
        if let picture {
            Image(uiImage: picture.image)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: picture.isCutout ? 0 : 30))
        } else {
            Text(String(name.prefix(1)).uppercased())
                .font(.custom("AsideHost-Medium", fixedSize: 400))
                .minimumScaleFactor(0.05)
                .lineLimit(1)
        }
    }
}

private struct Ghost: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if scheme == .dark {
            content.grayscale(1).contrast(0.7).brightness(0.05).opacity(0.3)
        } else {
            content.grayscale(1).contrast(0.45).brightness(0.28).opacity(0.42)
        }
    }
}

/// Turns a vertical drag into money, one notch at a time.
@Observable
final class Pour {
    private(set) var amount: Money?
    private(set) var tilt = 0.0
    private(set) var size = 1.0
    @ObservationIgnored private var held = Money.zero
    @ObservationIgnored private var most = Money.zero
    @ObservationIgnored private var price = Money.zero
    @ObservationIgnored private var notch = Money.zero
    @ObservationIgnored private var isPastEnd = false

    private static let largestTilt = 0.09

    func begin(held: Money, price: Money, free: Money, currency: AsideCore.Currency) {
        self.held = held
        self.price = price
        most = held + min(max(price - held, .zero), max(free, .zero))
        notch = currency.notch(for: price)
        isPastEnd = false
        amount = held
    }

    func move(by distance: CGFloat, speed: CGFloat, height: CGFloat, feel: Feel, stays: Bool) {
        guard let current = amount, height > 0, price > .zero else { return }
        let wanted = Double(held.minor) - Double(distance / height) * Double(price.minor)
        let steps = (wanted / Double(notch.minor)).rounded()
        let next = wanted >= Double(most.minor) ? most : min(max(Money(minor: Int(steps) * notch.minor), .zero), most)
        let isBeyond = wanted > Double(most.minor) + Double(price.minor) * 0.05
        if isBeyond, !isPastEnd { feel.edge() }
        isPastEnd = isBeyond
        if next != current {
            withAnimation(.snappy(duration: 0.14)) { amount = next }
            feel.tick(level: Double(next.minor) / Double(price.minor))
        }
        guard !stays else { return }
        withAnimation(.smooth(duration: 0.16)) {
            tilt = min(max(Double(speed) / 9000, -Self.largestTilt), Self.largestTilt)
        }
    }

    /// Call after the money has moved, so the colour never flickers back.
    func end() {
        amount = nil
        withAnimation(.slosh) { tilt = 0 }
    }

    /// A small jump for the moment something is fully paid.
    func jump() {
        withAnimation(.spring(duration: 0.22)) { size = 1.07 } completion: {
            withAnimation(.spring(duration: 0.5, bounce: 0.5)) { self.size = 1 }
        }
    }
}
