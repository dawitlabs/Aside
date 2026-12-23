import AsideCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Namespace private var zoom

    var body: some View {
        @Bindable var model = model
        ZStack {
            Color.ground.ignoresSafeArea()
            switch model.launch {
            case .loading: EmptyView()
            case .blocked(let message): blocked(message)
            case .ready where !model.state.hasStarted: StartView().transition(.opacity)
            case .ready: home
            }
        }
        .animation(.easeOut(duration: 0.35), value: model.state.hasStarted)
        .foregroundStyle(Color.ink)
        .tint(Color.ink)
        .font(.body17)
        .task { await model.load() }
        .onOpenURL { model.returned(from: $0) }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in model.wake() }
        .onChange(of: phase) { _, phase in
            model.lock.follow(phase)
            if phase == .active { model.wake() }
        }
        .alert("Check your money", isPresented: $model.recoveryMessage.isPresent) {} message: { Text(model.recoveryMessage ?? "") }
    }

    private var home: some View {
        @Bindable var model = model
        return NavigationStack(path: $model.path) {
            HomeView(zoom: zoom)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .thing(let id): ThingView(id: id).zooms(from: id, in: zoom)
                    case .month: MonthView()
                    case .graphs: GraphsView()
                    case .settings: SettingsView()
                    case .bought: BoughtView()
                    case .converter: ConverterView()
                    case .loans: LoansView()
                    case .bank: BankView()
                    }
                }
        }
        .overlay(alignment: .bottom) { if model.couldNotSave { saveProblem } }
    }

    private var saveProblem: some View {
        HStack {
            Text("Your last change is not saved yet.").frame(maxWidth: .infinity, alignment: .leading)
            Button("Try again") { model.retrySave() }.fontWeight(.semibold).frame(minHeight: 44)
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .background(Color.soft, in: .rect(cornerRadius: 22))
        .padding(.horizontal, 12)
    }

    private func blocked(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Aside can’t open your money").font(.title28)
            Text(message).foregroundStyle(Color.quiet)
        }
        .padding(24)
    }
}

extension View {
    @ViewBuilder
    func zooms(from id: Plan.ID, in space: Namespace.ID) -> some View {
        if #available(iOS 18, *) { navigationTransition(.zoom(sourceID: id, in: space)) } else { self }
    }

    @ViewBuilder
    func zoomSource(_ id: Plan.ID, in space: Namespace.ID) -> some View {
        if #available(iOS 18, *) { matchedTransitionSource(id: id, in: space) } else { self }
    }
}

extension Binding where Value == String? {
    var isPresent: Binding<Bool> {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }
}
