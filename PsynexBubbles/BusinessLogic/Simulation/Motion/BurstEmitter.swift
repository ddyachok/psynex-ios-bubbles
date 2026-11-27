//
//  BurstEmitter.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Foundation
import simd

/// Launch parameters of one bubble flying out of the seed.
nonisolated struct BurstShot: Equatable, Sendable {
    /// Seconds after the burst starts that the bubble launches.
    var delay: Float
    /// Launch velocity in pt/s; y points down.
    var velocity: SIMD2<Float>
}

/// Spreads the bubbles along an upward fan, each with its own delay.
nonisolated enum BurstEmitter {
    private enum Constants {
        /// Seconds from the first launch to the last.
        static let duration: Float = 0.45
        /// Above one: launches are dense at the start and sparse at the end.
        static let delayExponent: Float = 1.6
        /// Half-angle of the fan in degrees for a gentle release.
        static let narrowHalfFan: Float = 45
        /// Half-angle of the fan in degrees for a fast swipe.
        static let wideHalfFan: Float = 70
        /// Release speed in pt/s that opens the fan fully.
        static let fullSwipeSpeed: Float = 3000
        /// Launch speeds in pt/s.
        static let speed: ClosedRange<Float> = 900...1500
        /// Random angle in degrees added to each shot.
        static let angleJitter: Float = 6
        /// Hard limit in degrees, so no bubble flies sideways or down.
        static let maximumHalfFan: Float = 70
        /// Straight up in degrees, since y grows downwards.
        static let straightUp: Float = -90
    }

    /// Launch parameters of one bubble of the burst.
    ///
    /// Bubbles alternate left and right of vertical. The delays follow a power curve, so most bubbles
    /// launch early.
    ///
    /// - Parameters:
    ///   - index: Position of the bubble in the burst.
    ///   - count: Bubbles in the burst.
    ///   - releaseVelocity: Release velocity of the gesture in pt/s; a faster swipe widens the fan.
    ///   - generator: Source of randomness, advanced by the call.
    static func shot(
        index: Int,
        count: Int,
        releaseVelocity: SIMD2<Float>,
        generator: inout SeededGenerator
    ) -> BurstShot {
        let share = Float(index) / Float(max(count, 1))
        let delay = Constants.duration * pow(share, Constants.delayExponent)

        let swipe = min(simd_length(releaseVelocity) / Constants.fullSwipeSpeed, 1)
        let halfFan = simd_mix(Constants.narrowHalfFan, Constants.wideHalfFan, swipe)
        let side: Float = index.isMultiple(of: 2) ? -1 : 1
        let jitter = Constants.angleJitter * (2 * generator.nextUnit() - 1)
        let offset = min(max(halfFan * generator.nextUnit() + jitter, 0), Constants.maximumHalfFan)
        // Zero degrees points right and y grows downwards, so -90° is straight up.
        let degrees = Measurement(value: Double(Constants.straightUp + side * offset), unit: UnitAngle.degrees)
            .converted(to: .radians)
            .value
        let angle = Float(degrees)

        let speed = simd_mix(Constants.speed.lowerBound, Constants.speed.upperBound, generator.nextUnit())

        return BurstShot(delay: delay, velocity: speed * SIMD2(cos(angle), sin(angle)))
    }
}
