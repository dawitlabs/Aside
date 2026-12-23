import CoreHaptics

/// The touch language of the app: a tick for each notch, a thud when money lands, a rising roll when something is fully paid.
final class Feel {
    private var engine: CHHapticEngine?
    private var lastTick = ContinuousClock.now

    private static let shortestGap = Duration.milliseconds(28)

    /// Starting the engine takes a moment, which would make the first tick late.
    func warmUp() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = engine ?? (try? makeEngine())
        try? engine?.start()
    }

    /// `level` goes from 0 to 1. Ticks grow firmer as something fills up.
    func tick(level: Double = 0.3) {
        let now = ContinuousClock.now
        guard now - lastTick > Self.shortestGap else { return }
        lastTick = now
        play([tap(0, 0.3 + 0.35 * level, 0.45 + 0.4 * level)])
    }

    func press() { play([tap(0, 0.45, 0.5)]) }

    func edge() { play([tap(0, 0.85, 0.9)]) }

    func settle() { play([tap(0, 0.75, 0.25), hum(0.01, 0.14, 0.45, 0.1)]) }

    func refuse() { play([tap(0, 0.5, 0.15), tap(0.11, 0.4, 0.1)]) }

    func complete() {
        let roll = (0..<9).map { step in
            let part = Double(step) / 8
            return tap(0.42 * (1 - (1 - part) * (1 - part)), 0.25 + 0.4 * part, 0.3 + 0.5 * part)
        }
        play(roll + [tap(0.5, 1, 0.35), hum(0.51, 0.3, 0.7, 0.12)])
    }

    private func tap(_ time: Double, _ strength: Double, _ sharpness: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: Self.values(strength, sharpness), relativeTime: time)
    }

    private func hum(_ time: Double, _ length: Double, _ strength: Double, _ sharpness: Double) -> CHHapticEvent {
        let fade = CHHapticEventParameter(parameterID: .sustained, value: 0)
        let decay = CHHapticEventParameter(parameterID: .decayTime, value: Float(length))
        return CHHapticEvent(
            eventType: .hapticContinuous, parameters: Self.values(strength, sharpness) + [fade, decay],
            relativeTime: time, duration: length
        )
    }

    private static func values(_ strength: Double, _ sharpness: Double) -> [CHHapticEventParameter] {
        [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(strength)),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness)),
        ]
    }

    /// Haptics are a bonus, so a phone that can't play them stays quiet.
    private func play(_ events: [CHHapticEvent]) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try engine ?? makeEngine()
            self.engine = engine
            try engine.start()
            try engine.makePlayer(with: CHHapticPattern(events: events, parameters: [])).start(atTime: CHHapticTimeImmediate)
        } catch {
            engine = nil
        }
    }

    private func makeEngine() throws -> CHHapticEngine {
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        engine.resetHandler = { @Sendable [weak self] in
            Task { @MainActor in self?.engine = nil }
        }
        return engine
    }
}
