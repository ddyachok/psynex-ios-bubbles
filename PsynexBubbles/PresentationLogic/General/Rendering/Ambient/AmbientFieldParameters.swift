//
//  AmbientFieldParameters.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 27.11.2026.
//

import Foundation
import simd

/// Where the background's colour fields are at one moment, worked out once per update.
///
/// The orbit, the breathing, the bloom spring and the hue drift are the same for every pixel of
/// a frame. The `ambientField` shader used to work them out again for each of the screen's three
/// million pixels, about 36 trigonometric and exponential calls per pixel; with these numbers
/// passed in it needs 6. The layout mirrors `ambient::Field` in `AmbientField.metal`.
nonisolated enum AmbientFieldParameters {
    // MARK: - Nested Types

    /// One soft colour field of the background.
    private struct Field {
        /// Resting centre as a share of the screen.
        let target: SIMD2<Float>
        /// Reach as a share of the screen width.
        let reach: Float
        /// Opacity at the centre.
        let strength: Float
        /// Seconds per orbit.
        let period: Float
    }

    private enum Constants {
        /// Orbit periods are different and coprime-ish, so the fields never line up twice.
        static let fields = [
            Field(target: SIMD2(0.12, 0.24), reach: 0.55, strength: 0.13, period: 23),
            Field(target: SIMD2(0.82, 0.62), reach: 0.60, strength: 0.12, period: 29),
            Field(target: SIMD2(0.62, 0.92), reach: 0.55, strength: 0.11, period: 37),
            Field(target: SIMD2(0.30, 0.68), reach: 0.45, strength: 0.07, period: 31)
        ]

        /// Seconds after the scene appears when the first field starts to bloom.
        static let bloomStart: Float = 0.08
        /// Seconds between the blooms of two fields.
        static let bloomStagger: Float = 0.07
        /// SwiftUI-style spring of the bloom: `.spring(response:dampingFraction:)`.
        static let bloomResponse: Float = 0.9
        static let bloomDamping: Float = 0.88
        /// The fields shine brighter while they bloom: a bell around this time, in seconds.
        static let bloomPeakTime: Float = 0.5
        static let bloomPeakWidth: Float = 0.35
        static let bloomPeakBoost: Float = 1.6
        /// Fields start as a quarter of their size at the seed.
        static let bloomStartReach: Float = 0.25
        /// Faster fade-in than the movement, so a field is visible before it arrives.
        static let bloomFadeSpeed: Float = 1.5

        /// Each field starts its cycles at a different phase, in radians.
        static let phaseStep: Float = 1.7
        /// Orbit radius in screen widths.
        static let orbitRadius: Float = 0.11
        /// The second axis runs slower, so the path is a Lissajous figure, not a circle.
        static let orbitAxisRatio: Float = 0.77
        static let orbitPhaseRatio: Float = 1.3
        /// Seconds of the Psynex "breathing" loop.
        static let breathPeriod: Float = 7.5
        static let breathDepth: Float = 0.06
        /// Seconds for a hue drift and back.
        static let hueCycle: Float = 41
        static let hueBase: Float = 0.35
        static let hueDepth: Float = 0.35
        /// Dark mode needs stronger fields to show on a dark canvas.
        static let darkGain: Float = 1.6
        /// The Gaussian falloff reaches about 14 % at the field's reach.
        static let falloffShare: Float = 0.5
    }

    // MARK: - Properties(static)

    /// Floats per field. Mirrors `ambient::stride` in `AmbientField.metal`.
    static let stride = 5
    /// Fields in the background. Mirrors `ambient::fieldCount`.
    static let fieldCount = Constants.fields.count

    // MARK: - Methods(static)

    /// Packs every field for the shader: centre x and y in points, falloff, weight and hue shift.
    ///
    /// - Parameters:
    ///   - elapsed: Seconds since the opening started.
    ///   - size: Size of the background in points (pt).
    ///   - origin: Where the opening blooms from, in points (pt).
    ///   - isDark: Whether the dark canvas is shown.
    /// - Returns: ``stride`` floats per field, ``fieldCount`` fields.
    static func values(elapsed: Float, size: SIMD2<Float>, origin: SIMD2<Float>, isDark: Bool) -> [Float] {
        let width = size.x
        let boost = 1 + Constants.bloomPeakBoost * bell(elapsed, centre: Constants.bloomPeakTime, width: Constants.bloomPeakWidth)
        let gain = isDark ? Constants.darkGain : 1
        var values: [Float] = []
        values.reserveCapacity(stride * fieldCount)

        for (index, field) in Constants.fields.enumerated() {
            let delay = Constants.bloomStart + Constants.bloomStagger * Float(index)
            let progress = spring(elapsed - delay, response: Constants.bloomResponse, damping: Constants.bloomDamping)
            let arrival = simd_clamp(progress, 0, 1)
            let phase = Float(index) * Constants.phaseStep
            let orbit = 2 * Float.pi * elapsed / field.period
            let drift = width * Constants.orbitRadius * SIMD2(
                sin(orbit + phase),
                cos(orbit * Constants.orbitAxisRatio + phase * Constants.orbitPhaseRatio)
            )
            // The spring overshoots, so the centre follows the raw progress, like the shader's `mix`.
            let centre = origin + (field.target * size + drift * arrival - origin) * progress
            let breath = 1 + Constants.breathDepth * sin(2 * Float.pi * elapsed / Constants.breathPeriod + phase)
            let reach = (Constants.bloomStartReach + (1 - Constants.bloomStartReach) * arrival) * field.reach * width * breath
            let weight = field.strength * gain * boost * simd_clamp(progress * Constants.bloomFadeSpeed, 0, 1)
            let hue = Constants.hueBase + Constants.hueDepth * sin(2 * Float.pi * elapsed / Constants.hueCycle + phase)

            values.append(centre.x)
            values.append(centre.y)
            values.append(1 / max(reach * reach * Constants.falloffShare, .leastNormalMagnitude))
            values.append(weight)
            values.append(hue)
        }

        return values
    }

    /// Step response of a damped spring, the curve SwiftUI uses for `.spring(response:dampingFraction:)`.
    private static func spring(_ time: Float, response: Float, damping: Float) -> Float {
        guard time > 0 else {
            return 0
        }

        let omega = 2 * Float.pi / response
        let damped = omega * (1 - damping * damping).squareRoot()

        return 1 - exp(-damping * omega * time) * (cos(damped * time) + damping * omega / damped * sin(damped * time))
    }

    /// A Gaussian bump: 1 at `centre`, falling off over `width`.
    private static func bell(_ value: Float, centre: Float, width: Float) -> Float {
        let offset = (value - centre) / width

        return exp(-offset * offset)
    }
}
