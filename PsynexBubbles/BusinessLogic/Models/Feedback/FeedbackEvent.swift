//
//  FeedbackEvent.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Moments that get a sound or a haptic.
nonisolated enum FeedbackEvent: Equatable, Sendable {
    /// A gesture started: wake the engines so the first pop has no delay.
    case prepare
    /// The seed settled at the end of the opening.
    case settle
    /// The finger picked up the seed.
    case grab
    /// The dragged seed rose past the midline, where releasing it opens the scene.
    case thresholdCrossed
    /// The seed opened and the bubbles fly out.
    case burst
    /// The user popped a bubble of this size.
    ///
    /// `pan` is the horizontal position on screen, from -1 on the left to 1 on the right.
    case pop(BubbleSizeClass, pan: Float)
    /// The scene left the screen: stop the engines to save power.
    case suspend
}
