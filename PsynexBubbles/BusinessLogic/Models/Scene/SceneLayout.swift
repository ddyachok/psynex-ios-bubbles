//
//  SceneLayout.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// A rectangle in scene points, with y pointing down.
nonisolated struct SceneRect: Equatable, Sendable {
    /// Top-left corner in points.
    var minimum: SIMD2<Float>
    /// Bottom-right corner in points.
    var maximum: SIMD2<Float>
    
    /// Width and height in points.
    var size: SIMD2<Float> { maximum - minimum }
    /// Midpoint in points.
    var center: SIMD2<Float> { (minimum + maximum) / 2 }
}

/// Screen geometry the simulation needs.
nonisolated struct SceneLayout: Equatable, Sendable {
    // MARK: - Nested Types

    private enum Constants {
        /// Points between the screen edge and the content.
        static let sideMargin: Float = 4
        /// Points from the bottom safe area up to the resting seed.
        static let seedRestOffset: Float = 96
        /// Square points of content per bubble; sets the bubble count.
        static let areaPerBubble: Float = 10200
        /// The scene holds at least 20 bubbles and at most one per person, so no face repeats.
        static let bubbleCountRange = 20...Person.catalog.count
        /// Screen width in points that ``BubbleSizeClass/baseRadius`` is designed for.
        static let referenceWidth: Float = 402
        /// Limits on the radius scale, so bubbles stay readable on small and large screens.
        static let radiusScaleRange: ClosedRange<Float> = 0.9...1.1
        /// Upward release speed in pt/s that counts as a flick and opens the seed below the midline.
        static let flickSpeed: Float = 900
        /// A flick opens the seed only after it has risen this share of the way to the midline,
        /// so a quick nudge at the bottom does not open it by accident.
        static let flickMinimumLiftShare: Float = 1.0 / 3
    }

    // MARK: - Properties(public)

    /// Scene size in points.
    var size: SIMD2<Float>
    /// Top safe-area inset in points.
    var safeTop: Float
    /// Bottom safe-area inset in points.
    var safeBottom: Float

    /// Areas bubbles never cover, such as the skip button.
    var exclusions: [SceneRect] = []

    /// The area bubbles stay in once they are inside it.
    var contentRect: SceneRect {
        SceneRect(
            minimum: SIMD2(Constants.sideMargin, safeTop),
            maximum: SIMD2(size.x - Constants.sideMargin, size.y - safeBottom)
        )
    }

    /// Where the seed rests: centred, a fixed distance above the bottom safe area.
    var seedRest: SIMD2<Float> {
        SIMD2(size.x / 2, size.y - safeBottom - Constants.seedRestOffset)
    }

    /// Releasing the seed above this height opens it.
    var midline: Float { size.y / 2 }

    /// Bubbles for this screen: one per 10 200 pt² of content, clamped to 20 and the number of people.
    var bubbleCount: Int {
        let area = contentRect.size.x * contentRect.size.y
        let count = Int((area / Constants.areaPerBubble).rounded())
        let range = Constants.bubbleCountRange
        
        return min(max(count, range.lowerBound), range.upperBound)
    }

    /// Factor applied to the base radii: screen width over 402 pt, clamped to 0.9...1.1.
    var radiusScale: Float {
        let range = Constants.radiusScaleRange
        
        return min(max(size.x / Constants.referenceWidth, range.lowerBound), range.upperBound)
    }

    // MARK: - Methods(public)

    /// Whether releasing the seed here opens the scene.
    ///
    /// Either the seed is above the ``midline``, or it is flicked upwards fast after rising a third
    /// of the way to the midline.
    ///
    /// - Parameters:
    ///   - position: The seed centre at release, in points (pt).
    ///   - velocity: The release velocity in points per second; negative `y` is upwards.
    func opensSeed(releasedAt position: SIMD2<Float>, velocity: SIMD2<Float>) -> Bool {
        guard position.y >= midline else {
            return true
        }

        let lift = seedRest.y - position.y
        let minimumLift = (seedRest.y - midline) * Constants.flickMinimumLiftShare

        return lift >= minimumLift && -velocity.y >= Constants.flickSpeed
    }
}
