import AsideCore
import SwiftUI

/// Where the money went. Bubbles can be picked up and thrown.
struct Bubbles: View {
    private struct Grab: Equatable {
        let id: Spending.Group
        let finger: CGPoint
        /// From the finger to the middle of the bubble.
        let reach: CGSize
    }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let spending: Spending
    let size: CGSize
    @Binding var chosen: Spending.Group?
    @State private var field = BubbleField()
    /// Goes back to nil by itself, also when scrolling takes the finger over.
    @GestureState private var grab: Grab?

    var body: some View {
        TimelineView(.animation(paused: field.isResting)) { time in
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(field.bubbles) { bubble in
                    face(bubble)
                        .gesture(drag(bubble))
                        .offset(x: bubble.x - bubble.radius, y: bubble.y - bubble.radius)
                }
            }
            .onChange(of: time.date) { last, now in field.advance(by: now.timeIntervalSince(last)) }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named("bubbles"))
        .onChange(of: spending, initial: true) { show() }
        .onChange(of: size) { show() }
        .onChange(of: field.bumps) { model.feel.tick(level: 0.6) }
        .onChange(of: grab) { _, grab in
            guard let grab else { return field.letGo() }
            choose(grab.id)
            field.hold(grab.id, atX: grab.finger.x + grab.reach.width, y: grab.finger.y + grab.reach.height)
            if reduceMotion { field.advance(by: 1.0 / 30) }
        }
    }

    private func show() {
        field.show(spending, width: size.width, height: size.height)
        if reduceMotion { field.settle() }
    }

    private func face(_ bubble: BubbleField.Bubble) -> some View {
        let isOn = bubble.id == chosen, amount = spending.shares.first { $0.group == bubble.id }?.amount ?? .zero
        return VStack(spacing: 2) {
            Image(systemName: bubble.id.symbol).font(.system(size: min(20, bubble.radius * 0.7)))
            if bubble.radius > 46 {
                Text(bubble.id.name).font(.host(15, .semibold)).padding(.top, 2)
                Text(model.text(amount)).font(.small14)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .foregroundStyle(isOn ? Tone.onBright : Color.ink)
        .frame(width: bubble.radius * 1.7)
        .frame(width: bubble.radius * 2, height: bubble.radius * 2)
        .background(isOn ? bubble.id.tone.bright : bubble.id.tone.ground, in: .circle)
        .contentShape(.circle)
        .onTapGesture { choose(bubble.id) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bubble.id.name)
        .accessibilityValue(model.text(amount))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(bubble.id) }
    }

    private func drag(_ bubble: BubbleField.Bubble) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("bubbles"))
            .updating($grab) { value, grab, _ in
                let reach = grab?.reach ?? CGSize(width: bubble.x - value.startLocation.x, height: bubble.y - value.startLocation.y)
                grab = Grab(id: bubble.id, finger: value.location, reach: reach)
            }
    }

    private func choose(_ id: Spending.Group) {
        guard chosen != id else { return }
        withAnimation(.easeOut(duration: 0.25)) { chosen = id }
        model.feel.press()
    }
}
