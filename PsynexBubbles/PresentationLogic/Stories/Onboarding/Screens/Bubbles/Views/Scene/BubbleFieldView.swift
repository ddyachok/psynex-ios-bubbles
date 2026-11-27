//
//  BubbleFieldView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// Draws what lies under the film: portraits, droplets and, without a film, matte rings.
///
/// One `Canvas` for all bubbles, redrawn from the view model's ``BubbleFrame`` every frame.
/// Rendered synchronously so portraits and the film layer above stay in the same frame.
/// It also receives the scene's touch gesture.
struct BubbleFieldView<ViewModel: BubblesViewModelType>: View {
    // MARK: - Properties

    let viewModel: ViewModel

    @Environment(\.colorSchemeContrast)
    private var contrast

    var body: some View {
        // Read outside the renderer so observation tracks it.
        let frame = viewModel.frame
        let assets = viewModel.assets
        let hasFilm = assets?.filmTable != nil && viewModel.overrides.filmStrategy != .off && !viewModel.isMatte
        let painter = BubblePainter(
            assets: assets,
            portraitOrder: viewModel.portraitOrder,
            hasFilm: hasFilm,
            hasDroplets: viewModel.qualityTier == .full,
            isContrastIncreased: contrast == .increased,
            finaleAge: frame.finaleAge
        )

        Canvas(rendersAsynchronously: false) { context, _ in
            for index in 0..<frame.count {
                painter.draw(frame.sprites[index], in: context)
            }
        }
        .accessibilityHidden(true)
    }
}
