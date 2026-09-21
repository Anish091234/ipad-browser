//
//  FrameBuffer.swift
//  DuoDeck
//
//  The output channel for cores that emit raw pixels.
//
//  No emulator core ships in this version, so nothing writes to this yet. It
//  exists because the shape of the output channel is the thing that is
//  expensive to change later — once GameDisplayView is written against it, a
//  core can be dropped in without touching the UI.
//

import Foundation
import CoreGraphics
import Observation

/// A published surface of frames, one per console screen.
///
/// Cores push into this from their own thread via `submit(_:for:)`, which
/// hops to the main actor. SwiftUI observes `image(for:)`.
@Observable
@MainActor
final class FrameBufferSource {

    /// Latest frame per screen slot.
    private(set) var frames: [ScreenSlot: CGImage] = [:]

    /// Frames delivered since the last reset. Surfaced in the pause menu as a
    /// rough FPS readout; useful when a core is misbehaving.
    private(set) var deliveredFrameCount: Int = 0

    nonisolated init() {}

    func image(for slot: ScreenSlot) -> CGImage? {
        frames[slot]
    }

    /// Called on the main actor once a frame is ready.
    func submit(_ image: CGImage, for slot: ScreenSlot) {
        frames[slot] = image
        deliveredFrameCount += 1
    }

    /// Convenience for cores running off the main thread.
    nonisolated func submitFromCoreThread(_ image: CGImage, for slot: ScreenSlot) {
        Task { @MainActor in
            self.submit(image, for: slot)
        }
    }

    func clear() {
        frames.removeAll()
        deliveredFrameCount = 0
    }
}

/// Helper for turning a core's packed pixel buffer into a `CGImage`.
///
/// Emulator cores almost always hand back a flat array of 16- or 32-bit
/// pixels. Putting the conversion here means each core does not reinvent it,
/// and means the nearest-neighbour vs. smoothed decision is made in one place.
enum FrameConverter {

    /// Builds an image from 32-bit BGRA pixels, the most common core output.
    static func image(fromBGRA pixels: UnsafeRawPointer,
                      width: Int,
                      height: Int,
                      bytesPerRow: Int) -> CGImage? {
        let byteCount = bytesPerRow * height
        guard let provider = CGDataProvider(
            dataInfo: nil,
            data: pixels,
            size: byteCount,
            releaseData: { _, _, _ in }
        ) else { return nil }

        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue:
                CGImageAlphaInfo.noneSkipFirst.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider,
            decode: nil,
            // Retro output is nearest-neighbour: interpolation turns pixel art
            // into mush. The display view also sets .interpolation(.none).
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}
