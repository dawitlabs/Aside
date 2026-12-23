import LocalAuthentication
import SwiftUI

/// Covers the whole app, sheets included, until its owner has been recognised.
@Observable
final class Lock {
    private(set) var needsFace = false
    private(set) var isAsking = false
    @ObservationIgnored private var isOn = false
    @ObservationIgnored private var shouldAsk = false
    @ObservationIgnored private var cover: UIWindow?

    func start(isOn: Bool) {
        self.isOn = isOn
        guard isOn else { return }
        needsFace = true
        show()
        Task { await ask() }
    }

    func turn(on: Bool) async -> Bool {
        guard await isOwner() else { return false }
        isOn = on
        return true
    }

    func follow(_ phase: ScenePhase) {
        guard isOn else { return }
        switch phase {
        case .background:
            needsFace = true
            shouldAsk = true
            show()
        case .inactive: show()
        case .active:
            if !needsFace { hide() } else if shouldAsk { Task { await ask() } }
        @unknown default: break
        }
    }

    func ask() async {
        guard !isAsking else { return }
        isAsking = true
        shouldAsk = false
        if await isOwner() {
            needsFace = false
            hide()
        }
        isAsking = false
    }

    private func isOwner() async -> Bool {
        let context = LAContext()
        var problem: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else {
            // Without a passcode the phone itself is open, and refusing here would lock its owner out for good.
            return problem?.code == LAError.passcodeNotSet.rawValue
        }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "See your money in Aside")) ?? false
    }

    private func show() {
        guard cover == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: LockView(lock: self))
        window.isHidden = false
        cover = window
    }

    private func hide() {
        cover?.isHidden = true
        cover = nil
    }
}

private struct LockView: View {
    let lock: Lock

    var body: some View {
        ZStack {
            Color.ground.ignoresSafeArea()
            ZStack {
                Circle().fill(Color.soft)
                Circle().fill(Color.ink).mask { SlantFill(level: 0.55, tilt: 0.06) }
            }
            .frame(width: 120, height: 120)
            .accessibilityHidden(true)
        }
        .overlay(alignment: .bottom) {
            if lock.needsFace, !lock.isAsking {
                Button("Unlock") { Task { await lock.ask() } }.buttonStyle(MainButton()).padding(24)
            }
        }
    }
}
