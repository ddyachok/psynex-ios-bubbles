//
//  DropletField.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// One droplet thrown off the rim of a popping film.
nonisolated struct Droplet: Equatable, Sendable {
    /// Centre in screen space, in points (pt).
    var position: SIMD2<Float>
    /// Radius in points (pt), between 1 and 2.
    var radius: Float
    /// Fades linearly from 1 to 0 over the droplet's life.
    var opacity: Float
}

/// Droplets as a closed-form function of the pop age, so nothing has to be stored.
nonisolated enum DropletField {
    // MARK: - Nested Types

    private enum Constants {
        /// Droplets per popping bubble.
        static let count = 5
        /// Seconds the hole takes to cross the diameter.
        static let sweepDuration: Float = 0.08
        /// Seconds a droplet stays visible.
        static let life: Float = 0.22
        /// Air drag time constant, in seconds.
        static let dragTime: Float = 0.12
        /// Downward acceleration, in points per second squared.
        static let gravity: Float = 600
        /// Launch speed as a share of the rim speed.
        static let speedShare: ClosedRange<Float> = 0.3...0.6
        /// Droplet radius, in points (pt).
        static let radius: ClosedRange<Float> = 1...2
        /// Scrambles the bubble seed into a per-droplet value.
        static let seedScramble: Float = 97
        /// The golden ratio's fractional part: consecutive droplets get well-spread values.
        static let goldenRatio: Float = 0.618
        /// Droplets leave sideways by up to half their outward speed.
        static let tangentSpread: Float = 0.5
    }

    // MARK: - Methods(static)

    /// Calls `body` for every droplet of a popping sprite that is alive at its current pop age.
    ///
    /// A droplet leaves when the opening hole reaches its point on the rim, then moves
    /// with exponential drag and gravity. Does nothing for a whole bubble.
    ///
    /// - Parameters:
    ///   - sprite: The bubble; only sprites with a `popAge` produce droplets.
    ///   - body: Receives each visible droplet.
    static func forEach(of sprite: BubbleSprite, body: DropletAction) {
        guard let popAge = sprite.popAge else {
            return
        }

        // The hole crosses the diameter during the sweep.
        let rimSpeed = 2 * sprite.radius / Constants.sweepDuration
        let gravity = FilmParameters.drainage(light: .zero) * Constants.gravity

        for index in 0..<Constants.count {
            let random = fract(sprite.seed * Constants.seedScramble + Float(index) * Constants.goldenRatio)
            let angle = 2 * Float.pi * (Float(index) / Float(Constants.count) + sprite.seed)
            let outward = SIMD2(cos(angle), sin(angle))
            // A droplet starts when the rim reaches its point on the circle.
            let start = simd_distance(outward, sprite.popOrigin) * Constants.sweepDuration / 2
            let age = popAge - start

            guard age > 0 else {
                continue
            }

            guard age < Constants.life else {
                continue
            }

            let range = Constants.speedShare
            let speed = rimSpeed * simd_mix(range.lowerBound, range.upperBound, random)
            let tangent = SIMD2(-outward.y, outward.x) * (random - Constants.tangentSpread)
            let velocity = (outward + tangent) * speed
            let travel = Constants.dragTime * (1 - exp(-age / Constants.dragTime))
            let position = sprite.center + outward * sprite.radius + velocity * travel + gravity * (age * age / 2)

            body(
                Droplet(
                    position: position,
                    radius: simd_mix(Constants.radius.lowerBound, Constants.radius.upperBound, random),
                    opacity: 1 - age / Constants.life
                )
            )
        }
    }

    private static func fract(_ value: Float) -> Float {
        value - value.rounded(.down)
    }
}
