//
//  AppState.swift
//  DuoDeck
//
//  One owner for every long-lived object, created once at launch.
//
//  These are passed down as a single environment object rather than eight
//  separate ones. Eight injections is eight chances to forget one and crash a
//  preview; one is one.
//

import SwiftUI
import Observation

@Observable
@MainActor
final class AppState {

    let settings: AppSettings
    let library: GameLibrary
    let cores: CoreManager
    let haptics: HapticsEngine
    let externalControllers: ExternalControllerManager
    let inputs: InputManager
    let layouts: ControllerLayoutStore
    let hinge: HingeManager
    let saves: SaveStateManager

    /// The game currently being played, if any. Driving navigation from here
    /// rather than from a NavigationPath means a launch triggered from
    /// anywhere — library, Continue Playing, a future Handoff — goes through
    /// exactly one code path.
    var activeGame: Game?

    init() {
        let settings = AppSettings()
        let haptics = HapticsEngine()
        haptics.strength = settings.hapticStrength

        let external = ExternalControllerManager()

        self.settings = settings
        self.haptics = haptics
        self.externalControllers = external
        self.library = GameLibrary()
        self.cores = CoreManager()
        self.inputs = InputManager(haptics: haptics, external: external)
        self.layouts = ControllerLayoutStore()
        self.hinge = HingeManager()
        self.saves = SaveStateManager.shared
    }

    var theme: Theme { Theme.theme(withID: settings.themeID) }
}

// MARK: - AppSettings

@Observable
@MainActor
final class AppSettings {

    var themeID: String {
        didSet { defaults.set(themeID, forKey: Keys.theme) }
    }

    var hapticStrength: HapticStrength {
        didSet { defaults.set(hapticStrength.rawValue, forKey: Keys.haptics) }
    }

    /// When on, DS games put their touch panel on the lower half and shrink
    /// the controls around it. When off, the touch panel is drawn small above
    /// a full-size controller — better for games that barely use the stylus.
    var dsTouchPanelMode: Bool {
        didSet { defaults.set(dsTouchPanelMode, forKey: Keys.dsTouch) }
    }

    /// Swaps A/B and X/Y for players whose muscle memory is a PlayStation or
    /// Xbox pad rather than a Nintendo one.
    var swapFaceButtons: Bool {
        didSet { defaults.set(swapFaceButtons, forKey: Keys.swapFace) }
    }

    /// Pause the moment the device is folded shut.
    var pauseOnClose: Bool {
        didSet { defaults.set(pauseOnClose, forKey: Keys.pauseOnClose) }
    }

    /// Write an automatic save state on exit, so Continue Playing resumes
    /// exactly where the player stopped.
    var quickResume: Bool {
        didSet { defaults.set(quickResume, forKey: Keys.quickResume) }
    }

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let theme = "DuoDeck.themeID"
        static let haptics = "DuoDeck.hapticStrength"
        static let dsTouch = "DuoDeck.dsTouchPanelMode"
        static let swapFace = "DuoDeck.swapFaceButtons"
        static let pauseOnClose = "DuoDeck.pauseOnClose"
        static let quickResume = "DuoDeck.quickResume"
    }

    init() {
        let defaults = UserDefaults.standard
        // Defaults chosen so a first launch is already the configuration most
        // players would pick: subtle haptics on, pause on close, quick resume.
        defaults.register(defaults: [
            Keys.theme: Theme.duoDeckBlack.id,
            Keys.haptics: HapticStrength.medium.rawValue,
            Keys.dsTouch: true,
            Keys.swapFace: false,
            Keys.pauseOnClose: true,
            Keys.quickResume: true
        ])

        themeID = defaults.string(forKey: Keys.theme) ?? Theme.duoDeckBlack.id
        hapticStrength = HapticStrength(
            rawValue: defaults.string(forKey: Keys.haptics) ?? ""
        ) ?? .medium
        dsTouchPanelMode = defaults.bool(forKey: Keys.dsTouch)
        swapFaceButtons = defaults.bool(forKey: Keys.swapFace)
        pauseOnClose = defaults.bool(forKey: Keys.pauseOnClose)
        quickResume = defaults.bool(forKey: Keys.quickResume)
    }
}
