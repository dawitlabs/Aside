import AsideCore
import SwiftUI

/// The month as a few full screens. The ink rises and falls with each number.
struct RecapView: View {
    private struct Page {
        let words: String
        let number: String
        let after: String
        let level: Double
        var plans: [Plan] = []
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recap: Recap
    @State private var index = 0
    @State private var level = 0.0
    @State private var tilt = 0.0

    var body: some View {
        let pages = pages
        let page = pages[min(index, pages.count - 1)]
        ZStack {
            Color.ground.ignoresSafeArea()
            content(page, count: pages.count, colour: .ink)
            ZStack {
                Color.ink.ignoresSafeArea()
                content(page, count: pages.count, colour: .ground).accessibilityHidden(true)
            }
            .mask { SlantFill(level: level, tilt: tilt).ignoresSafeArea() }
            .allowsHitTesting(false)
            HStack(spacing: 0) {
                Button { go(-1, pages) } label: { Color.clear.contentShape(.rect) }.accessibilityLabel("Back").disabled(index == 0).frame(width: 110)
                Button { go(1, pages) } label: { Color.clear.contentShape(.rect) }.accessibilityLabel(index == pages.count - 1 ? "Done" : "Next")
            }
            .buttonStyle(.plain)
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.ink)
                    .frame(width: 44, height: 44).background(Color.soft, in: .circle)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Close")
            .padding(.trailing, 20)
        }
        .onAppear {
            #if DEBUG
            index = min(ScreenCheck.page, pages.count - 1)
            #endif
            pour(to: pages[index].level)
        }
    }

    private func content(_ page: Page, count: Int, colour: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { place in Circle().fill(colour.opacity(place == index ? 1 : 0.25)).frame(width: 8, height: 8) }
            }
            .frame(height: 44)
            .accessibilityHidden(true)
            Spacer()
            if !page.plans.isEmpty {
                HStack(spacing: 14) {
                    ForEach(page.plans.prefix(3)) { plan in
                        ColourObject(name: plan.name, picture: plan.photos.first.flatMap(model.shelf.picture), level: 1).frame(maxWidth: 190, maxHeight: 220)
                    }
                }
            }
            Text(page.words).font(.title28)
            Text(page.number).font(.host(76, .medium, like: .largeTitle)).tracking(-2).lineLimit(1).minimumScaleFactor(0.35)
            Text(page.after).font(.sentence).tracking(-0.5)
            Spacer()
        }
        .foregroundStyle(colour)
        .padding(.horizontal, 28).padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .id(index)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }

    private var pages: [Page] {
        let month = recap.first.noon.formatted(.dateTime.month(.wide))
        var pages = [Page(words: "In \(month) you spent", number: model.text(recap.spent), after: recap.earned > .zero ? "and \(model.text(recap.earned)) came in." : "in total.", level: 0.18)]
        if let biggest = recap.biggest {
            let share = biggest.amount.part(of: recap.spent)
            pages.append(Page(words: "Most of it went to", number: biggest.group.name, after: "\(model.text(biggest.amount)), or \(share.formatted(.percent.precision(.fractionLength(0)))).", level: min(max(share, 0.1), 0.94)))
        }
        if let day = recap.busiestDay {
            pages.append(Page(words: "The most expensive day was", number: day.noon.formatted(.dateTime.day().month(.abbreviated)), after: "\(model.text(recap.busiestDayTotal)) in one day.", level: min(max(recap.busiestDayTotal.part(of: recap.spent), 0.1), 0.94)))
        }
        if recap.saved > .zero { pages.append(Page(words: "You set aside", number: model.text(recap.saved), after: "for things you want.", level: 0.72)) }
        if !recap.bought.isEmpty {
            pages.append(Page(words: "You planned it, and bought", number: recap.bought.count == 1 ? recap.bought[0].name : "\(recap.bought.count) things", after: "with money you had ready.", level: 0, plans: recap.bought))
        }
        let quiet = recap.daysWithoutSpending
        if quiet > 0, recap.first.adding(months: 1) <= model.today { pages.append(Page(words: "You spent nothing at all on", number: "\(quiet) \(quiet == 1 ? "day" : "days")", after: "That was \(month).", level: 1)) }
        return pages
    }

    private func go(_ step: Int, _ pages: [Page]) {
        let next = index + step
        guard next < pages.count else { return dismiss() }
        guard next >= 0 else { return }
        withAnimation(.easeOut(duration: 0.25)) { index = next }
        if next == pages.count - 1 { model.feel.complete() } else { model.feel.settle() }
        pour(to: pages[next].level)
    }

    private func pour(to next: Double) {
        guard !reduceMotion else { level = next; return }
        withAnimation(.easeOut(duration: 0.18)) { tilt = next > level ? 0.05 : -0.05 }
        withAnimation(.spring(duration: 0.9, bounce: 0.2)) { level = next }
        withAnimation(.slosh.delay(0.18)) { tilt = 0 }
    }
}
