//
//  SeedHintView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

private enum Constants {
    /// Distance from the seed's centre to the hint's baseline: the seed radius plus a gap.
    static let gapAboveSeed: CGFloat = 52
}

/// Hint standing above the resting seed.
///
/// Appears with ``HintRevealRenderer`` and ``MotionTokens/reveal``, and leaves faster with
/// ``MotionTokens/dismiss`` when the user grabs the seed.
struct SeedHintView<ViewModel: BubblesViewModelType>: View {
    // MARK: - Properties

    let viewModel: ViewModel

    @Environment(\.colorSchemeContrast)
    private var contrast

    var body: some View {
        if let layout = viewModel.layout {
            Text(.onboardingHintPullUp)
                .font(.headline)
                .foregroundStyle(Color(contrast == .increased ? .ink : .muted))
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, CGFloat(layout.size.y - layout.seedRest.y) + Constants.gapAboveSeed)
                .textRenderer(HintRevealRenderer(progress: viewModel.isHintVisible ? 1 : 0))
                .animation(
                    viewModel.isHintVisible ? MotionTokens.reveal : MotionTokens.dismiss,
                    value: viewModel.isHintVisible
                )
                .allowsHitTesting(false)
                .accessibilityHidden(!viewModel.isHintVisible)
        }
    }
}
