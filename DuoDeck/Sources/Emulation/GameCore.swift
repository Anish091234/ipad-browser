//
//  GameCore.swift
//  DuoDeck
//
//  The boundary between DuoDeck's UI and whatever is actually running.
//
//  This protocol is deliberately wider than the sketch it came from. That
//  sketch had `func buttonDown(_:)` / `saveState()` and nothing else, which is
//  fine for Pong and falls apart on contact with a real emulator core for
//  three reasons:
//
//    * A core is not driven by the UI. It runs its own clock on its own
//      thread and *emits* frames and audio. A protocol with no output channel
//      forces the UI to poll, which is exactly how you get frame tearing.
//    * A core has more than one screen. The DS has two, and DuoDeck's whole
//      premise is putting them on opposite sides of a fold. `ScreenSlot` is
//      the reason the player view does not need an `if isDS` anywhere.
//    * Save state is not a method with no arguments. It is bytes plus a
//      screenshot plus metadata, and it can fail.
//
//  Getting this interface right now is what lets the rest of the app be built
//  and finished before a single line of emulator code exists.
//

import Foundation
import CoreGraphics

// MARK: - Systems

enum GameSystem: String, Codable, CaseIterable, Sendable {
    case duodeck   // built-in games, e.g. Pong
    case gb, gbc, gba
    case nds
    case nes, snes
    case genesis

    var displayName: String {
        switch self {
        case .duodeck: "DuoDeck"
        case .gb: "Game Boy"
        case .gbc: "Game Boy Color"
        case .gba: "Game Boy Advance"
        case .nds: "DS"
        case .nes: "NES"
        case .snes: "SNES"
        case .genesis: "Genesis"
        }
    }

    var shortName: String {
        switch self {
        case .duodeck: "DECK"
        case .gb: "GB"
        case .gbc: "GBC"
        case .gba: "GBA"
        case .nds: "DS"
        case .nes: "NES"
        case .snes: "SNES"
        case .genesis: "GEN"
        }
    }

    /// True for systems that drive two panels. These are the ones that get the
    /// dual-screen treatment across the fold.
    var isDualScreen: Bool { self == .nds }
}

// MARK: - Screens

/// Which physical half of the Duo a console screen is destined for.
///
/// `primary` is the upper half when folded; `secondary` is the lower half,
/// nearest the player's hands. On a DS those map to the top panel and the
/// touch panel respectively, which is the mapping that makes DS mode work
/// without any special-casing.
enum ScreenSlot: String, Codable, Sendable, CaseIterable {
    case primary
    case secondary
}

/// The native geometry of one console screen.
struct ScreenSpec: Equatable, Sendable {
    var slot: ScreenSlot
    var width: Int
    var height: Int
    /// True if this screen accepts stylus/finger input on the real hardware.
    var acceptsTouch: Bool = false

    var aspectRatio: CGFloat {
        guard height > 0 else { return 1 }
        return CGFloat(width) / CGFloat(height)
    }

    /// The DS panels. 256x192 each, bottom one touch-sensitive.
    static let dsTop = ScreenSpec(slot: .primary, width: 256, height: 192)
    static let dsBottom = ScreenSpec(slot: .secondary, width: 256, height: 192,
                                     acceptsTouch: true)
}

/// Everything the UI needs to know about a core's video output.
struct VideoSpec: Equatable, Sendable {
    var screens: [ScreenSpec]
    var framesPerSecond: Double

    var isDualScreen: Bool { screens.count > 1 }

    func screen(for slot: ScreenSlot) -> ScreenSpec? {
        screens.first { $0.slot == slot }
    }
}

// MARK: - Rendering

/// How a core hands pixels to SwiftUI.
///
/// Two cases, because DuoDeck has to serve both a SpriteKit game written in
/// Swift and, later, an emulator that produces a raw framebuffer. Making the
/// UI understand this enum once means `GameDisplayView` never changes again.
enum GameRenderer {
    /// A native game that renders itself. The associated value is an
    /// `SKScene`, kept as `Any` here so this file stays free of SpriteKit and
    /// can be compiled into a core that does not use it.
    case scene(Any)
    /// A core that emits raw frames.
    case framebuffer(FrameBufferSource)
}

// MARK: - Lifecycle

enum CoreState: Equatable, Sendable {
    case idle
    case running
    case paused
    case stopped
    case failed(String)
}

enum GameCoreError: LocalizedError {
    case unsupportedROM(String)
    case missingBIOS(String)
    case stateIncompatible
    case notLoaded

    var errorDescription: String? {
        switch self {
        case .unsupportedROM(let name):
            "\(name) is not a format this core can run."
        case .missingBIOS(let system):
            "\(system) needs a BIOS file before it can start. Add one in Settings."
        case .stateIncompatible:
            "That save state was made by a different version of this core."
        case .notLoaded:
            "No game is loaded."
        }
    }
}

// MARK: - The protocol

/// Anything DuoDeck can play.
///
/// Implementations own a thread. Every method here is called from the main
/// actor and must return promptly — do the work by signalling the core's own
/// loop, not by blocking.
@MainActor
protocol GameCore: AnyObject {

    // Identity
    static var system: GameSystem { get }
    static var supportedFileExtensions: [String] { get }

    var videoSpec: VideoSpec { get }
    /// Controls this core actually reads. Drives which buttons the controller
    /// draws, so a Game Boy game does not show X and Y.
    var supportedInputs: Set<GameInput> { get }

    var state: CoreState { get }
    var renderer: GameRenderer { get }

    // Lifecycle
    func load(rom: ROMReference) throws
    func start()
    func pause()
    func resume()
    func stop()
    func reset()

    // Input
    func setInput(_ input: GameInput, pressed: Bool)
    /// Touch on a console screen. Cores without a touch panel ignore it.
    func setTouch(_ touch: ScreenTouch?, on slot: ScreenSlot)

    // Speed
    /// 1.0 is native. The pause menu offers 1x/2x/4x.
    var speedMultiplier: Double { get set }

    // State
    func serializeState() throws -> Data
    func restoreState(from data: Data) throws
    /// PNG data for a save-state thumbnail, or nil if the core cannot
    /// currently produce one.
    func captureScreenshot() -> Data?
}

extension GameCore {
    var system: GameSystem { Self.system }

    /// Default: cores are assumed not to need touch.
    func setTouch(_ touch: ScreenTouch?, on slot: ScreenSlot) {}
}
