//
//  Theme.swift
//  DuoDeck
//
//  Console shells. The lower half of the Duo is the "body" of the machine, so
//  a theme is mostly about what that body is made of.
//
//  These are colour and material recipes only. No logos, no trademarked
//  colour names, no traced hardware. "Atomic Purple" describes translucent
//  purple plastic, which is a finish, not a brand — but the shapes stay
//  DuoDeck's own.
//

import SwiftUI

struct Theme: Identifiable, Equatable, Codable, Hashable {
    var id: String
    var name: String

    /// The console body — fills the controller half.
    var bodyTop: RGBA
    var bodyBottom: RGBA

    /// Button caps at rest.
    var buttonFace: RGBA
    /// Button caps while held.
    var buttonPressed: RGBA
    var buttonLabel: RGBA

    /// Used for highlights, the glow as the device folds, and selection.
    var accent: RGBA

    /// Bezel around the game screen.
    var bezel: RGBA

    /// Translucent shells get a lighter, glassier treatment.
    var isTranslucent: Bool = false

    var bodyGradient: LinearGradient {
        LinearGradient(
            colors: [bodyTop.color, bodyBottom.color],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// Codable colour. `Color` is not reliably Codable across platforms, and
/// themes need to round-trip through UserDefaults.
struct RGBA: Equatable, Codable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double = 1

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    static func hex(_ value: UInt32, alpha: Double = 1) -> RGBA {
        RGBA(
            r: Double((value >> 16) & 0xFF) / 255,
            g: Double((value >> 8) & 0xFF) / 255,
            b: Double(value & 0xFF) / 255,
            a: alpha
        )
    }
}

extension Theme {

    static let all: [Theme] = [
        .duoDeckBlack, .atomicPurple, .classicGray,
        .midnight, .oledBlack, .retroBeige, .transparentBlue
    ]

    static func theme(withID id: String) -> Theme {
        all.first { $0.id == id } ?? .duoDeckBlack
    }

    static let duoDeckBlack = Theme(
        id: "duodeck-black",
        name: "DuoDeck Black",
        bodyTop: .hex(0x2A2A2E),
        bodyBottom: .hex(0x161618),
        buttonFace: .hex(0x3C3C42),
        buttonPressed: .hex(0x565660),
        buttonLabel: .hex(0xF2F2F7),
        accent: .hex(0x5E5CE6),
        bezel: .hex(0x0A0A0C)
    )

    static let atomicPurple = Theme(
        id: "atomic-purple",
        name: "Atomic Purple",
        bodyTop: .hex(0x9A7BD0, alpha: 0.72),
        bodyBottom: .hex(0x5B3E96, alpha: 0.82),
        buttonFace: .hex(0xD9CCEF, alpha: 0.78),
        buttonPressed: .hex(0xB49BE0, alpha: 0.92),
        buttonLabel: .hex(0x2B1B45),
        accent: .hex(0xC08BFF),
        bezel: .hex(0x2B1B45),
        isTranslucent: true
    )

    static let classicGray = Theme(
        id: "classic-gray",
        name: "Classic Gray",
        bodyTop: .hex(0xC8C6BE),
        bodyBottom: .hex(0x9E9C94),
        buttonFace: .hex(0x6E6B78),
        buttonPressed: .hex(0x514F5A),
        buttonLabel: .hex(0xF5F4F0),
        accent: .hex(0x8E2A5B),
        bezel: .hex(0x70707A)
    )

    static let midnight = Theme(
        id: "midnight",
        name: "Midnight",
        bodyTop: .hex(0x1C2541),
        bodyBottom: .hex(0x0B132B),
        buttonFace: .hex(0x3A506B),
        buttonPressed: .hex(0x5BC0BE),
        buttonLabel: .hex(0xE8F1F2),
        accent: .hex(0x5BC0BE),
        bezel: .hex(0x060B18)
    )

    static let oledBlack = Theme(
        id: "oled-black",
        name: "OLED Black",
        bodyTop: .hex(0x000000),
        bodyBottom: .hex(0x000000),
        buttonFace: .hex(0x1A1A1A),
        buttonPressed: .hex(0x2E2E2E),
        buttonLabel: .hex(0xFFFFFF),
        accent: .hex(0x30D158),
        bezel: .hex(0x000000)
    )

    static let retroBeige = Theme(
        id: "retro-beige",
        name: "Retro Beige",
        bodyTop: .hex(0xE8DCC4),
        bodyBottom: .hex(0xC9B79A),
        buttonFace: .hex(0x8C3B3B),
        buttonPressed: .hex(0x6E2C2C),
        buttonLabel: .hex(0xF5EEE0),
        accent: .hex(0x8C3B3B),
        bezel: .hex(0x6B6152)
    )

    static let transparentBlue = Theme(
        id: "transparent-blue",
        name: "Transparent Blue",
        bodyTop: .hex(0x6FA8DC, alpha: 0.65),
        bodyBottom: .hex(0x2A5C8A, alpha: 0.85),
        buttonFace: .hex(0xCCE4F7, alpha: 0.75),
        buttonPressed: .hex(0x8FC1E8, alpha: 0.92),
        buttonLabel: .hex(0x10314D),
        accent: .hex(0x64D2FF),
        bezel: .hex(0x10314D),
        isTranslucent: true
    )
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.duoDeckBlack
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
