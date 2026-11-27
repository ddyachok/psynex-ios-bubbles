//
//  HintRevealRenderer.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// Reveals the hint letter by letter: each one rises a little, sharpens and fades in.
///
/// A custom `TextRenderer` as shown in Apple's WWDC24 session
/// [Create custom visual effects with SwiftUI](https://developer.apple.com/videos/play/wwdc2024/10151/).
struct HintRevealRenderer: TextRenderer {
    // MARK: - Nested Types

    private enum Constants {
        /// Share of the animation over which letter starts are spread; the last letter starts at 0.6.
        static let stagger = 0.6
        /// Points (pt) a letter rises while it appears.
        static let rise = 8.0
        /// Blur radius in points (pt) of a letter that has not appeared yet.
        static let blur = 4.0
    }

    // MARK: - Properties

    /// 0 hides every letter, 1 shows them all; animated by SwiftUI through ``animatableData``.
    var progress: Double

    /// Exposes ``progress`` to SwiftUI so the reveal interpolates between frames.
    var animatableData: Double {
        get {
            progress
        }
        set {
            progress = newValue
        }
    }

    /// Room outside the text bounds for the rise and the blur, so letters are not clipped.
    var displayPadding: EdgeInsets {
        EdgeInsets(top: Constants.rise, leading: Constants.blur, bottom: Constants.blur, trailing: Constants.blur)
    }

    // MARK: - Methods

    /// Draws each glyph with its own opacity, offset and blur from its place in the staggered reveal.
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let slices = layout.flatMap { line in
            line.flatMap { run in
                Array(run)
            }
        }
        let count = Double(max(slices.count, 1))

        for (index, slice) in slices.enumerated() {
            let delay = Double(index) / count * Constants.stagger
            let share = min(max((progress * (1 + Constants.stagger) - delay), 0), 1)
            var glyph = context
            glyph.opacity = share
            glyph.translateBy(x: 0, y: (1 - share) * Constants.rise)

            if share < 1 {
                glyph.addFilter(.blur(radius: (1 - share) * Constants.blur))
            }

            glyph.draw(slice)
        }
    }
}
