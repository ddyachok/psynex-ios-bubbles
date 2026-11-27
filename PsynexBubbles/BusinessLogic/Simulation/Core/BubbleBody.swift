//
//  BubbleBody.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// One bubble inside the simulation.
nonisolated struct BubbleBody: Sendable {
    // MARK: - Nested Types

    /// Lifecycle of a bubble. A state decides whether the bubble collides, is drawn and counts as
    /// remaining.
    enum State: Equatable, Sendable {
        /// The bubble the user drags to open the scene. Always at index 0.
        case seed
        /// Waiting for its turn to fly out. Not visible.

        case pending
        /// Growing and fading in after launch.
        case spawning
        /// Floating at full size, ready to pop.
        case alive
        /// Showing the pop animation; no longer collides.
        case popping
        /// Shrinking away because the device asked for fewer bubbles.

        case retiring
        /// Removed for the budget. Comes back when the device recovers.

        case dormant
        /// Popped by the user. Never comes back.

        case popped
    }

    // MARK: - Properties(public)

    /// Where the bubble is in its lifecycle.
    var state = State.popped
    /// Seconds since the current state began. Negative for a seed waiting to enter.
    var stateAge: Float = 0

    /// Time left before a pending or retiring bubble acts.
    var delay: Float = 0

    /// Center in scene points after the last step.
    var position = SIMD2<Float>.zero
    /// Center one step earlier, for interpolation and for the position-based velocity.
    var previousPosition = SIMD2<Float>.zero
    /// In pt/s.
    var velocity = SIMD2<Float>.zero
    /// Current radius in points, animated while spawning, retiring and in the finale.
    var radius: Float = 0
    /// Full radius in points the bubble grows to.
    var targetRadius: Float = 0
    /// Size the bubble was born with; picks the pop sound.
    var sizeClass = BubbleSizeClass.medium
    /// Stable random value in 0..<1 for per-bubble variation.
    var seed: Float = 0

    /// How far past the scene edges an arriving bubble may still be. Shrinks to zero.
    ///
    /// In points.
    var entryAllowance: Float = 0

    /// Components `(a, b)` of the stretch tensor `[[a, b], [b, -a]]`; see ``DeformationSpring``.
    var deformation = SIMD2<Float>.zero
    /// Rate of change of ``deformation`` per second.
    var deformationVelocity = SIMD2<Float>.zero

    /// Drawn outline as `exp(S)`, so collisions separate what the user sees.
    var shape = SIMD3<Float>(1, 0, 1)

    /// Wobble spring, tuned for ``springRadius``.
    var spring = DeformationSpring()
    /// Radius in points the cached spring was built for.
    var springRadius: Float = 0

    /// Rest shape for the current step, set by the acceleration of the bubble.
    var stretchEquilibrium = SIMD2<Float>.zero

    /// Touch point of the pop in bubble radii from the center, length at most 1.
    var popOrigin = SIMD2<Float>.zero

    /// A pressure wave on its way to this bubble.
    ///
    /// Seconds until it arrives.
    var waveDelay: Float?

    /// Velocity in pt/s the pressure wave adds on arrival.
    var wavePush = SIMD2<Float>.zero
    /// Wobble velocity the pressure wave adds on arrival.
    var waveStretch = SIMD2<Float>.zero

    /// `true` once the bubble is fully inside the scene edges.
    var isContained: Bool { entryAllowance == 0 }

    /// Whether the contact solver moves this bubble.
    var isCollidable: Bool {
        switch state {
        case .spawning, .alive, .retiring:
            true

        case .seed, .pending, .popping, .dormant, .popped:
            false
        }
    }

    /// Whether the bubble is drawn.
    var isVisible: Bool {
        switch state {
        case .seed, .spawning, .alive, .popping, .retiring:
            true

        case .pending, .dormant, .popped:
            false
        }
    }

    /// Counts towards the bubbles the user still has to pop.
    var isRemaining: Bool {
        switch state {
        case .pending, .spawning, .alive:
            true

        case .seed, .popping, .retiring, .dormant, .popped:
            false
        }
    }
}
