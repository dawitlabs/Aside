import SwiftUI

enum Tab: CaseIterable { case home, graphs, bank, more }

/// The four places of the app. Each keeps its scroll position while another one is open.
struct TabsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let zoom: Namespace.ID
    @State private var opened: Set<Tab> = [.home]
    @State private var isSpending = false
    @State private var isPlanning = false

    var body: some View {
        ZStack {
            ForEach(Tab.allCases.filter { opened.contains($0) || $0 == model.tab }, id: \.self) { tab in
                screen(tab)
                    .opacity(tab == model.tab ? 1 : 0)
                    .allowsHitTesting(tab == model.tab)
                    .accessibilityHidden(tab != model.tab)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 12) }
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        // Keeps what scrolls away from running through the clock.
        .overlay(alignment: .top) { Color.clear.frame(height: 0).background(Color.ground, ignoresSafeAreaEdges: .top) }
        .background(Color.ground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: model.tab, initial: true) { _, tab in opened.insert(tab) }
        .fullScreenCover(isPresented: $isPlanning) { PlanView().sheetLook() }
        .sheet(isPresented: $isSpending) { SpendView().sheetLook() }
        #if DEBUG
        .task {
            guard let name = ScreenCheck.sheet, model.tab == .home else { return }
            try? await Task.sleep(for: .seconds(1))
            isSpending = name == "spend"
            isPlanning = name == "plan"
        }
        #endif
    }

    @ViewBuilder
    private func screen(_ tab: Tab) -> some View {
        switch tab {
        case .home: HomeView(zoom: zoom) { isPlanning = true }
        case .graphs: GraphsView()
        case .bank: BankView()
        case .more: SettingsView()
        }
    }

    private var bar: some View {
        HStack(spacing: 4) {
            place(.home, "Home", "house")
            place(.graphs, "Graphs", "chart.bar")
            Menu {
                Button("Log money", systemImage: "arrow.up.arrow.down") { isSpending = true }
                Button("Plan something to buy", systemImage: "bag") { isPlanning = true }
            } label: {
                Image(systemName: "plus").font(.system(size: 21, weight: .semibold)).foregroundStyle(Color.ground)
                    .frame(width: 58, height: 52).background(Color.ink, in: .capsule)
            }
            .accessibilityLabel("Add")
            if model.readsBank { place(.bank, "Bank", "building.columns") }
            place(.more, "More", "ellipsis")
        }
        .padding(6)
        .background(.ultraThinMaterial, in: .capsule)
        .background(Color.raised.opacity(0.6), in: .capsule)
        .shadow(color: .black.opacity(0.18), radius: 22, y: 9)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.top, 8).padding(.bottom, 6)
    }

    private func place(_ tab: Tab, _ name: String, _ symbol: String) -> some View {
        let isOn = tab == model.tab
        return Button {
            guard !isOn else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.28)) { model.tab = tab }
            model.feel.tick()
        } label: {
            Image(systemName: symbol).symbolVariant(isOn ? .fill : .none).font(.system(size: 20, weight: .medium))
                .foregroundStyle(isOn ? Color.ink : Color.quiet)
                .frame(width: 58, height: 52)
                .background(isOn ? Color.ink.opacity(0.13) : .clear, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
