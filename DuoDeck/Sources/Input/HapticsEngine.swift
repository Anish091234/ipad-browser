//
//  HapticsEngine.swift
//  DuoDeck
//
//  Core Haptics patterns that make glass feel like plastic.
//
//  The point is differentiation, not strength. If every control fires the same
//  thump, the player learns nothing from it and turns haptics off. A d-pad
//  tick is short and sharp; Start is heavy and slightly longer; shoulders are
//  duller and broader. Your thumb can tell those apart without looking, which
//  is the whole reason to bother.
//

import Foundation
import CoreHaptics
import UIKit
import Observation

enum HapticStrength: String, CaseIterable, Codable, Identifiable {
    case off, light, medium, strong

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: "Off"
        case .light: "Light"
        case .medium: "Medium"
        case .strong: "Strong"
        }
    }

    /// Multiplier applied to every pattern's intensity.
    var scale: Float {
        switch self {
        case .off: 0
        case .light: 0.5
        case .medium: 0.8
        case .strong: 1.0
        }
    }
}

@MainActor
@Observable
final class HapticsEngine {

    var strength: HapticStrength = .medium

    private var engine: CHHapticEngine?
    private var supportsHaptics: Bool {
        CHHapticEngine.capabilitiesForHardware().supportsHaptics
    }

    /// Reused rather than created per tap; allocating a generator on each
    /// press is a known source of first-tap latency.
    private let fallbackLight = UIImpactFeedbackGenerator(style: .light)
    private let fallbackMedium = UIImpactFeedbackGenerator(style: .medium)
    private let fallbackHeavy = UIImpactFeedbackGenerator(style: .heavy)

    init() {
        prepare()
    }

    func prepare() {
        guard supportsHaptics else {
            fallbackLight.prepare()
            fallbackMedium.prepare()
            fallbackHeavy.prepare()
            return
        }
        do {
            let engine = try CHHapticEngine()
            // The engine is stopped when the app backgrounds and after audio
            // session interruptions. Without these handlers haptics silently
            // stop working partway through a session.
            engine.stoppedHandler = { _ in
                Task { @MainActor [weak self] in self?.engine = nil }
            }
            engine.resetHandler = { [weak engine] in
                try? engine?.start()
            }
            try engine.start()
            self.engine = engine
        } catch {
            self.engine = nil
        }
    }

    /// Fired on press-down. Release is intentionally silent — real buttons
    /// click going down, not coming up.
    func play(_ feel: InputFeel) {
        guard strength != .off else { return }

        guard supportsHaptics, let engine else {
            playFallback(feel)
            return
        }

        let recipe = Recipe(feel)
        let scale = strength.scale

        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity,
                                       value: recipe.intensity * scale),
                CHHapticEventParameter(parameterID: .hapticSharpness,
                                       value: recipe.sharpness)
            ],
            relativeTime: 0
        )

        do {
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            playFallback(feel)
        }
    }

    private func playFallback(_ feel: InputFeel) {
        switch feel {
        case .tick, .soft: fallbackLight.impactOccurred(intensity: CGFloat(strength.scale))
        case .impact, .shoulder: fallbackMedium.impactOccurred(intensity: CGFloat(strength.scale))
        case .heavy: fallbackHeavy.impactOccurred(intensity: CGFloat(strength.scale))
        }
    }

    /// Intensity/sharpness pairs tuned so the five feels are distinguishable
    /// by thumb alone.
    private struct Recipe {
        let intensity: Float
        let sharpness: Float

        init(_ feel: InputFeel) {
            switch feel {
            case .tick:     (intensity, sharpness) = (0.55, 0.95)
            case .impact:   (intensity, sharpness) = (0.80, 0.70)
            case .shoulder: (intensity, sharpness) = (0.70, 0.35)
            case .heavy:    (intensity, sharpness) = (1.00, 0.50)
            case .soft:     (intensity, sharpness) = (0.40, 0.30)
            }
        }
    }
}
