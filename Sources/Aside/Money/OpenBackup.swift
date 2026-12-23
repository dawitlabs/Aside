import AsideCore
import SwiftUI

extension View {
    /// Picks a backup, shows what is in it, and asks before it replaces anything.
    func opensBackup(isPresented: Binding<Bool>) -> some View { modifier(OpenBackup(isPresented: isPresented)) }
}

private struct OpenBackup: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool
    @State private var opened: OpenedBackup?
    @State private var problem: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.data]) { result in
                guard case .success(let file) = result else { return }
                Task { await open(file) }
            }
            .alert("Use this backup?", isPresented: Binding(get: { opened != nil }, set: { if !$0 { opened = nil } }), presenting: opened) { backup in
                Button(model.state.hasStarted ? "Replace everything" : "Use it", role: model.state.hasStarted ? .destructive : nil) { Task { await use(backup) } }
                Button("Cancel", role: .cancel) {}
            } message: { Text(summary($0.state)) }
            .alert("That didn’t work", isPresented: $problem.isPresent) {} message: { Text(problem ?? "") }
    }

    private func summary(_ state: AppState) -> String {
        let free = model.text(state.book.balances.free, in: state.book.currency)
        let count = state.book.plans.count(where: \.isOpen)
        let what = "It has \(free) free and \(count) \(count == 1 ? "thing" : "things") you want."
        return model.state.hasStarted ? "\(what) It replaces the money and photos in Aside now." : what
    }

    private func open(_ file: URL) async {
        do {
            opened = try await model.openBackup(file)
        } catch BackupFile.Problem.notABackup {
            problem = "That file is not an Aside backup."
        } catch BackupFile.Problem.madeByNewerVersion {
            problem = "This backup was made by a newer version of Aside. Update the app first."
        } catch {
            problem = "That backup is damaged or incomplete. Nothing was changed."
        }
    }

    private func use(_ backup: OpenedBackup) async {
        do {
            try await model.use(backup)
            model.feel.complete()
        } catch {
            problem = "The photos could not be saved. Check that your iPhone has free space. Nothing was changed."
        }
    }
}
