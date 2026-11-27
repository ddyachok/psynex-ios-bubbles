//
//  StartButton.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// Accessible button laid over the last bubble, with a caption below it.
///
/// The bubble itself is drawn by the Canvas; this view adds a clear hit area of the bubble's
/// size plus the caption, so VoiceOver and taps reach the start action. It follows the bubble
/// every frame and shows in ``BubblesPhase/lastOne`` and in the still mode.
struct StartButton<ViewModel: BubblesViewModelType>: View {
    // MARK: - Properties

    let viewModel: ViewModel

    /// The sprite marked as the last bubble in the current frame.
    private var lastBubble: BubbleSprite? {
        let frame = viewModel.frame

        return (0..<frame.count).lazy
            .map { index in
                frame.sprites[index]
            }
            .first { sprite in
                sprite.isLast
            }
    }

    /// Whether the last bubble is on screen and can be tapped.
    private var isShown: Bool {
        viewModel.phase == .lastOne || viewModel.mode == .still
    }

    var body: some View {
        if isShown, let bubble = lastBubble, let layout = viewModel.layout {
            let diameter = CGFloat(bubble.radius) * 2

            Button(action: viewModel.didTapStart) {
                VStack(spacing: Spacing.medium) {
                    Color.clear
                        .frame(width: diameter, height: diameter)

                    Text(.onboardingStart)
                        .font(.title2.bold())
                        .foregroundStyle(Color(.ink))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .transition(.psynexAppear)
            .padding(.horizontal, Spacing.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .offset(
                x: CGFloat(bubble.center.x - layout.size.x / 2),
                y: CGFloat(bubble.center.y - bubble.radius)
            )
        }
    }
}
