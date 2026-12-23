import Testing
@testable import AsideCore

@Suite struct BubbleFieldTests {
    private func spending(_ amounts: [Int]) throws -> Spending {
        var book = Book(currency: .dollar)
        for (amount, category) in zip(amounts, Category.allCases) { try book.spend(entry(amount), on: category) }
        return book.spending(from: today, through: today)
    }

    private func isTidy(_ field: BubbleField, width: Double = 390, height: Double = 372) -> Bool {
        field.bubbles.enumerated().allSatisfy { place, a in
            let isInside = a.x - a.radius >= 0 && a.y - a.radius >= 0 && a.x + a.radius <= width && a.y + a.radius <= height
            return isInside && field.bubbles.dropFirst(place + 1).allSatisfy { b in
                let x = a.x - b.x, y = a.y - b.y
                return (x * x + y * y).squareRoot() > a.radius + b.radius - 1
            }
        }
    }

    @Test(arguments: [[100], [4640, 3115, 2700, 1980, 1245, 700], [9000, 1, 1, 1, 1, 1, 1, 1, 1, 1], [5, 5, 5, 5, 5, 5, 5, 5, 5, 5]])
    func comesToRestWithoutOverlap(amounts: [Int]) throws {
        var field = BubbleField()
        field.show(try spending(amounts), width: 390, height: 372)
        var seconds = 0.0
        while !field.isResting, seconds < 6 {
            field.advance(by: 1.0 / 60)
            seconds += 1.0 / 60
        }
        #expect(field.isResting && isTidy(field) && field.bubbles.count == amounts.count)
        #expect(field.bubbles.allSatisfy { $0.radius >= 24 })
        #expect(field.bubbles.map(\.radius) == field.bubbles.map(\.radius).sorted(by: >))
    }

    @Test func aHeldBubbleFollowsTheFingerAndPushesTheRest() throws {
        var field = BubbleField()
        field.show(try spending([300, 200, 100]), width: 390, height: 372)
        field.settle()
        let small = field.bubbles[2].id, start = field.bubbles[0]
        for _ in 0..<30 {
            field.hold(small, atX: start.x, y: start.y)
            field.advance(by: 1.0 / 60)
        }
        #expect(abs(field.bubbles[2].x - start.x) < 0.01 && field.bumps > 0 && field.bubbles[0].x != start.x)
        #expect(!field.isResting)
        field.letGo()
        field.settle()
        #expect(field.isResting && isTidy(field))
    }

    @Test func anotherMonthKeepsWhatStays() throws {
        var field = BubbleField()
        field.show(try spending([300, 200, 100]), width: 390, height: 372)
        field.settle()
        let old = field.bubbles[0]
        field.show(try spending([50, 200]), width: 390, height: 372)
        #expect(field.bubbles.count == 2 && field.bubbles.contains { $0.id == old.id && $0.x == old.x && $0.radius == old.radius })
        field.show(try spending([]), width: 390, height: 372)
        #expect(field.bubbles.isEmpty && field.isResting)
    }
}
