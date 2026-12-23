import Foundation

/// Circles that push each other away and gather in the middle. The bigger the share, the bigger the circle.
public struct BubbleField: Equatable, Sendable {
    public struct Bubble: Identifiable, Equatable, Sendable {
        public let id: Spending.Group
        public fileprivate(set) var x: Double
        public fileprivate(set) var y: Double
        public fileprivate(set) var radius = 8.0
        fileprivate var aim = 8.0
        fileprivate var speedX = 0.0
        fileprivate var speedY = 0.0
    }

    public private(set) var bubbles: [Bubble] = []
    public private(set) var isResting = true
    /// Goes up each time the held bubble runs into another one.
    public private(set) var bumps = 0
    private var width = 0.0
    private var height = 0.0
    private var held: (id: Spending.Group, x: Double, y: Double)?
    private var touching: Set<Spending.Group> = []
    private var quietSteps = 0
    private var steps = 0
    private var waiting = 0.0

    private static let step = 1.0 / 120
    private static let gap = 4.0
    /// Small enough to leave room to move, and never too small for a finger.
    private static let filled = 0.52, smallest = 25.0

    public init() {}

    public static func == (left: BubbleField, right: BubbleField) -> Bool {
        left.bubbles == right.bubbles && left.isResting == right.isResting && left.bumps == right.bumps
    }

    /// Bubbles that stay keep their place and grow or shrink from there.
    public mutating func show(_ spending: Spending, width: Double, height: Double) {
        self.width = width
        self.height = height
        let most = min(width, height) * 0.33
        bubbles = spending.shares.enumerated().map { place, share in
            let angle = Double(place) * 2.4, away = min(width, height) * 0.24
            var bubble = bubbles.first { $0.id == share.group } ?? Bubble(id: share.group, x: width / 2 + cos(angle) * away, y: height / 2 + sin(angle) * away)
            let part = Double(share.amount.minor) / Double(max(spending.total.minor, 1))
            bubble.aim = min(max((part * Self.filled * width * height / .pi).squareRoot(), Self.smallest), most)
            return bubble
        }
        if let held, !bubbles.contains(where: { $0.id == held.id }) { self.held = nil }
        wake()
    }

    public mutating func hold(_ id: Spending.Group, atX x: Double, y: Double) {
        if held?.id != id { touching = [] }
        held = (id, x, y)
        wake()
    }

    /// It keeps the speed it had, so it can be thrown.
    public mutating func letGo() {
        held = nil
        wake()
    }

    public mutating func advance(by seconds: Double) {
        // After a pause the clock has run on, and one big leap would throw everything around.
        waiting += min(max(seconds, 0), 1.0 / 30)
        while waiting >= Self.step, !isResting {
            waiting -= Self.step
            move()
        }
    }

    /// Straight to the end, for people who don't want motion.
    public mutating func settle() {
        for _ in 0..<3000 where !isResting { move() }
        isResting = true
    }

    private mutating func wake() {
        isResting = bubbles.isEmpty
        quietSteps = 0
        steps = 0
    }

    private mutating func move() {
        let before = bubbles
        steps += 1
        // The pull fades after two seconds. Otherwise the bubbles creep around each other for half a minute.
        let pull = held == nil ? min(max(1 - Double(steps - 240) / 180, 0), 1) : 1
        for index in bubbles.indices {
            bubbles[index].radius += (bubbles[index].aim - bubbles[index].radius) * 0.06
            if let held, held.id == bubbles[index].id {
                bubbles[index].x = held.x
                bubbles[index].y = held.y
            } else {
                bubbles[index].x += bubbles[index].speedX + (width / 2 - bubbles[index].x) * 0.0007 * pull
                bubbles[index].y += bubbles[index].speedY + (height / 2 - bubbles[index].y) * 0.0009 * pull
            }
        }
        var met: Set<Spending.Group> = []
        for _ in 0..<5 {
            for first in bubbles.indices { for second in bubbles.indices where second > first { part(first, second, &met) } }
            for index in bubbles.indices { keepInside(index) }
        }
        bumps += met.subtracting(touching).count
        touching = met
        var most = 0.0
        for index in bubbles.indices {
            let x = bubbles[index].x - before[index].x, y = bubbles[index].y - before[index].y
            most = max(most, abs(x), abs(y), abs(bubbles[index].radius - before[index].radius))
            // A finger moves in small jerks, so the speed of a throw is taken over a few steps.
            let isHeld = held?.id == bubbles[index].id
            bubbles[index].speedX = isHeld ? bubbles[index].speedX * 0.8 + x * 0.2 : x * 0.965
            bubbles[index].speedY = isHeld ? bubbles[index].speedY * 0.8 + y * 0.2 : y * 0.965
        }
        quietSteps = most < 0.02 && held == nil ? quietSteps + 1 : 0
        isResting = quietSteps > 20
    }

    private mutating func part(_ first: Int, _ second: Int, _ met: inout Set<Spending.Group>) {
        let a = bubbles[first], b = bubbles[second]
        let x = b.x - a.x, y = b.y - a.y, distance = max((x * x + y * y).squareRoot(), 0.001)
        let overlap = a.radius + b.radius + Self.gap - distance
        guard overlap > 0 else { return }
        if held?.id == a.id { met.insert(b.id) }
        if held?.id == b.id { met.insert(a.id) }
        // The lighter one gives way more, and the held one not at all.
        let weightA = held?.id == a.id ? .infinity : a.radius * a.radius, weightB = held?.id == b.id ? .infinity : b.radius * b.radius
        let partA = weightA == .infinity ? 0 : weightB == .infinity ? 1 : weightB / (weightA + weightB)
        bubbles[first].x -= x / distance * overlap * partA
        bubbles[first].y -= y / distance * overlap * partA
        bubbles[second].x += x / distance * overlap * (1 - partA)
        bubbles[second].y += y / distance * overlap * (1 - partA)
    }

    private mutating func keepInside(_ index: Int) {
        let edge = bubbles[index].radius + 4
        bubbles[index].x = min(max(bubbles[index].x, edge), max(width - edge, edge))
        bubbles[index].y = min(max(bubbles[index].y, edge), max(height - edge, edge))
    }
}
