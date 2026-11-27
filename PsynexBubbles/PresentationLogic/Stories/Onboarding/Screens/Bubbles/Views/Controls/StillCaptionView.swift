//
//  StillCaptionView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

private enum Constants {
    /// Points between the caption's last line and the top of the still bubble.
    static let gapAboveBubble: CGFloat = 32
    /// Points between the top controls and the caption.
    static let gapBelowControls: CGFloat = 16
    /// At the largest text sizes the caption shrinks to fit between the controls and the bubble.
    static let minimumScale: CGFloat = 0.5
}

/// The sentence above the still bubble: the others will open later.
///
/// Shown only in ``PresentationMode/still``, where it replaces the burst. VoiceOver reads it
/// first, before the start button and Skip.
struct StillCaptionView<ViewModel: BubblesViewModelType>: View {
    // MARK: - Properties

    let viewModel: ViewModel

    @Environment(\.colorSchemeContrast)
    private var contrast

    var body: some View {
        let frame = viewModel.frame

        if frame.count >= 1, let layout = viewModel.layout {
            let bubble = frame.sprites[0]
            // The lowest of the top controls, which the scene keeps clear.
            let top = CGFloat(layout.exclusions.map(\.maximum.y).max() ?? layout.safeTop) + Constants.gapBelowControls
            let bottom = CGFloat(bubble.center.y - bubble.radius) - Constants.gapAboveBubble

            // A fixed region, so the caption never asks the screen for more height than it has.
            Text(.onboardingPeopleLater)
                .font(.title3)
                .foregroundStyle(Color(contrast == .increased ? .ink : .muted))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(Constants.minimumScale)
                .padding(.horizontal, Spacing.large)
                .frame(maxWidth: .infinity)
                .frame(height: max(bottom - top, 0), alignment: .bottom)
                .padding(.top, top)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)
                .accessibilitySortPriority(AccessibilityOrder.caption)
        }
    }
}
