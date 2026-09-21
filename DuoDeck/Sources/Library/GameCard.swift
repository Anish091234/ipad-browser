//
//  GameCard.swift
//  DuoDeck
//

import SwiftUI
import UIKit

/// A game in the grid.
///
/// Playtime is on the card rather than hidden in a detail sheet, because
/// "12h 42m" is the single most useful thing the library can tell you about
/// a game you half-remember.
struct GameCard: View {
    @Environment(\.theme) private var theme
    let game: Game
    var onPlay: () -> Void

    var body: some View {
        Button(action: onPlay) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(theme.bodyGradient)

                    if let artwork = artworkImage {
                        Image(uiImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        // No cover art: the system badge doubles as the
                        // placeholder, so an unadorned library still scans.
                        Text(game.system.shortName)
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(theme.buttonLabel.color.opacity(0.35))
                    }

                    if game.isFavorite {
                        VStack {
                            HStack {
                                Spacer()
                                Image(systemName: "star.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(theme.accent.color)
                                    .padding(7)
                            }
                            Spacer()
                        }
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                Text(game.title)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .foregroundStyle(.primary)

                Text(game.playtimeSeconds > 0
                     ? game.playtimeDescription
                     : game.system.displayName)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    private var artworkImage: UIImage? {
        guard let filename = game.artworkFilename else { return nil }
        let url = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DuoDeck/Artwork/\(filename)")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}

/// The "Continue Playing" hero.
struct ContinueCard: View {
    @Environment(\.theme) private var theme
    let game: Game
    var onPlay: () -> Void

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(game.title)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .lineLimit(1)

                    Text("\(game.playtimeDescription) · \(game.lastPlayedDescription)")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(theme.buttonLabel.color.opacity(0.65))

                    Label("Continue", systemImage: "play.fill")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(theme.accent.color))
                        .foregroundStyle(.white)
                        .padding(.top, 4)
                }

                Spacer()

                Text(game.system.shortName)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(theme.buttonLabel.color.opacity(0.4))
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 20).fill(theme.bodyGradient)
            )
            .foregroundStyle(theme.buttonLabel.color)
        }
        .buttonStyle(.plain)
    }
}
