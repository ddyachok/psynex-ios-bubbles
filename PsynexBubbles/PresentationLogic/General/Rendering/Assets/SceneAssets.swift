//
//  SceneAssets.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// Everything that has to be ready before the first burst frame.
struct SceneAssets {
    /// Round portraits in the order of the bubbles.
    var portraits: [Image] = []
    /// The "you" sign of the last bubble.
    var selfMark: Image?
    /// The thin-film texture. `nil` when the film cannot be drawn.
    var filmTable: Image?
}

/// Prepares the scene's images before the first frame.
protocol SceneAssetsLoaderType {
    /// Loads portraits, the self mark and the film texture; missing pieces stay `nil` or empty.
    func load() async -> SceneAssets
}

/// Loads portraits and the self mark from the repository and builds the film texture in parallel.
///
/// The film texture is kept only when ``BubbleFilm`` precompiles with it, so a shader
/// that fails to compile turns the film off instead of stalling the first burst frame.
struct SceneAssetsLoader: SceneAssetsLoaderType {
    // MARK: - Nested Types

    private enum Constants {
        /// Diameter of the largest bubble on the widest screen at 3x.
        static let portraitPixels = 256
        /// Diameter of the last bubble at 3x.
        static let markPixels = 720
    }

    // MARK: - Properties(public)

    /// The source of rendered portraits and the self mark.
    let repository: any PortraitRepositoryProtocol

    // MARK: - Methods(public)

    /// Loads all assets concurrently and returns whatever succeeded.
    func load() async -> SceneAssets {
        async let portraits = repository.portraits(of: Person.catalog, pixelDiameter: Constants.portraitPixels)
        async let mark = repository.mark(
            String(localized: .onboardingSelfMark),
            pixelDiameter: Constants.markPixels
        )
        async let table = FilmTableImage.make()

        var assets = SceneAssets()
        assets.portraits = await portraits.map { image in
            Image(decorative: image, scale: 1)
        }
        assets.selfMark = await mark.map { image in
            Image(decorative: image, scale: 1)
        }

        guard let table = await table else {
            return assets
        }

        let image = Image(decorative: table, scale: 1)

        if await BubbleFilm.precompile(table: image) {
            assets.filmTable = image
        }

        return assets
    }
}
