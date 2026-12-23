# Gotchas

- **The app target runs on the main actor by default.** Any closure iOS calls on another thread must be `@Sendable` or `nonisolated`, and so must a `Shape`. SwiftUI also draws animations on its own thread, so this includes the closure in `UIColor { traits in }`. Getting it wrong compiles without a warning and closes the app at random moments.
- **Use the `.photosPicker` modifier, not the `PhotosPicker` view.** The view's label closure is `@Sendable`, so it can't read the screen's state.
- **`Weight` inside a `Font` extension means `Font.Weight`.** The app's own type is called `Face`.
- **The linker needs the real SDK version.** `Package.swift` passes it. Without it, iOS draws old controls. Change it there after an SDK update.
- **`swift-build` can crash with signal 11 on Linux.** That is the tool. Run the build again.
- **`xtool dev` signs with whichever Apple account xtool is signed in to**, and registers the bundle ID there.
- **To see one screen with made-up money,** set `ASIDE_SCREEN` on a debug build. The names are in `ScreenCheck.swift`, and `home/spend` opens a sheet on top of a screen. `ASIDE_DARK=1` and `ASIDE_LIGHT=1` set the look. It never touches real money.
