//
//  PerformanceHUDView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// Debug overlay. Off by default so it does not disturb measurements.
///
/// Shows the average and target frame rate, the worst frame, the count of long frames,
/// the simulation step cost, the bubble count and the quality tier. Hidden from VoiceOver
/// and from touches.
struct PerformanceHUDView<ViewModel: BubblesViewModelType>: View {
    // MARK: - Properties

    let viewModel: ViewModel

    var body: some View {
        if let readout = viewModel.readout {
            Text(verbatim: description(of: readout))
                .font(.caption.monospacedDigit())
                .padding(Spacing.extraSmall)
                .background(.thinMaterial, in: .rect(cornerRadius: Spacing.cornerRadius))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Methods

    private func description(of readout: PerformanceReadout) -> String {
        let fps = readout.framesPerSecond.formatted(.number.precision(.fractionLength(0)))
        let rate = readout.refreshRate.formatted(.number.precision(.fractionLength(0)))
        let worst = Duration.seconds(readout.worstFrame).formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 1)))
        let step = (readout.stepCost / .microseconds(1)).formatted(.number.precision(.fractionLength(0)))

        return """
        \(fps) fps · target \(rate) Hz
        worst \(worst) · long \(readout.longFrames)
        step \(step) µs · bubbles \(readout.bubbles) · \(readout.tier)
        """
    }
}
