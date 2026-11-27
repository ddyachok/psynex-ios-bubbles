//
//  SimulationConfiguration.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Tuning constants of the simulation. Distances are in points, times in seconds.
nonisolated struct SimulationConfiguration: Sendable {
    // MARK: - Properties(static)

    /// The tuned values the app ships with.
    static let standard = Self()

    // MARK: - Properties(public)

    /// Length of one physics step in seconds: 120 Hz, the ProMotion refresh rate.
    var timeStep: Float = 1 / 120
    /// Longest frame in seconds the simulation catches up on. After a stall the scene slows down
    /// instead of running many steps at once.
    var maximumFrameDuration: Float = 0.1

    /// Spring pulling every bubble to the attractor. Stronger sideways, so the cluster takes the
    /// tall shape of the screen and keeps room to move with the tilt.
    ///
    /// Stiffness per axis, in 1/s².
    var attraction = SIMD2<Float>(8, 4.5)

    /// Beyond this distance the pull stops growing, so far bubbles glide in instead of being flung.
    ///
    /// In points.
    var attractionFalloff: Float = 120

    /// Time constant of the drag towards the air flow. Short enough to damp the pull near critically,
    /// so the cluster settles without sloshing.
    ///
    /// In seconds.
    var airDragTime: Float = 0.2

    /// Speed cap in pt/s, so a hard push cannot fling a bubble off screen in one frame.
    var maximumSpeed: Float = 2500

    /// Contact solver passes per step. More passes settle crowded clusters better at a higher cost.
    var collisionIterations = 3
    /// Share of an overlap corrected per pass, from 0 to 1. Below 1 the correction spreads over the
    /// passes and does not jitter.
    var collisionStiffness: Float = 0.6

    /// Extra distance kept between bubbles so they never visibly touch.
    ///
    /// In points.
    var collisionGap: Float = 2

    /// A newborn bubble repels the others with a strength ramping up over this time.
    ///
    /// In seconds.
    var spawnCollisionRamp: Float = 0.12

    /// Stiffness of the soft push away from the content edges, in 1/s².
    var boundarySpring: Float = 60
    /// Distance in points from the content edge at which the boundary spring starts to push.
    var boundaryMargin: Float = 12

    /// Speed at which a bubble arriving from outside is brought inside the edges.
    ///
    /// In pt/s.
    var entrySpeed: Float = 80

    /// Seconds a new bubble takes to grow to full size.
    var spawnGrowthDuration: Float = 0.35
    /// Seconds of the fade-in at spawn. Shorter than the growth, so the bubble is opaque early.
    var spawnFadeDuration: Float = 0.08
    /// Share of the full radius a bubble is born with.
    var spawnInitialScale: Float = 0.2
    /// Seconds the pop animation lasts before the bubble is removed.
    var popDuration: Float = 0.3
    /// Seconds a retired bubble takes to shrink away.
    var retireDuration: Float = 0.6
    /// Seconds between retirements, so bubbles leave one by one.
    var retireStagger: Float = 0.08
    /// Seconds between returning bubbles entering from the edges.
    var returnStagger: Float = 0.12

    /// Radius of the resting seed in points.
    var seedRadius: Float = 34
    /// Radius of the seed at the midline in points; it grows while it is dragged up.
    var seedRaisedRadius: Float = 54

    /// A touch this far outside the seed still grabs it: the first touch must never miss.
    ///
    /// In points.
    var seedGrabMargin: Float = 40

    /// A finger that stops moving sends no events, so the held seed forgets its velocity this fast.
    ///
    /// Time constant in seconds.
    var heldSeedVelocityDecay: Float = 0.08

    /// Duration of the critically damped return to the rest point.
    ///
    /// In seconds.
    var seedReturnResponse: Float = 0.4

    /// Points the seed must drop back below the midline before the threshold tick can fire again.
    var thresholdHysteresis: Float = 10

    /// The seed enters from below the screen and grows in on a slightly underdamped spring.
    ///
    /// Share of the full radius the seed starts with.
    var seedEntryScale: Float = 0.3

    /// Period of the entry spring in seconds.
    var seedEntryResponse: Float = 0.55
    /// Damping ratio of the entry spring; below 1 gives one small overshoot.
    var seedEntryDampingRatio: Float = 0.78

    /// The background starts blooming before the seed rises.
    ///
    /// In seconds.
    var seedEntryDelay: Float = 0.25

    /// Radius of the start button as a share of the screen width.
    var finaleRadiusShare: Float = 0.27
    /// Period in seconds of the critically damped pull of the last bubble to the center.
    var finaleResponse: Float = 0.6

    /// Time constant of the last bubble growing into the start button.
    ///
    /// In seconds.
    var finaleGrowthTime: Float = 0.2

    /// How far the start button breathes in and out, as a share of its radius.
    var finaleBreathDepth: Float = 0.015

    /// One breath of the start button, the same 7.5 s loop as the Psynex background.
    ///
    /// In seconds.
    var finaleBreathPeriod: Float = 7.5

    /// Returning bubbles enter at a height between these shares of the screen.
    var returnHeights: ClosedRange<Float> = 0.25...0.75

    /// Horizontal speed in pt/s of a bubble returning from an edge.
    var returnSpeed: Float = 220

    // The wobble answers events only: one visible overshoot, never a sustained ring.
    /// The spring coefficients are cached and rebuilt only after the radius changes this much.
    ///
    /// In points.
    var springRebuildRadiusChange: Float = 0.5

    /// Wobble frequency in hertz of a bubble of ``deformationReferenceRadius``. Other sizes scale as
    /// `R^-3/2`, see ``DeformationSpring``.
    var deformationReferenceFrequency: Float = 2.75
    /// Radius in points the reference frequency is given for.
    var deformationReferenceRadius: Float = 40
    /// Limits on the wobble frequency in hertz, so tiny and huge bubbles stay readable.
    var deformationFrequencyRange: ClosedRange<Float> = 1.8...4

    /// 0.75 is a SwiftUI bounce of 0.25: one soft rebound, like Apple Music's 80 % swipe damping.
    var deformationDampingRatio: Float = 0.75

    /// Soft limit of the drawn stretch amplitude, on a log scale: 0.12 makes a bubble about 13 %
    /// longer along one axis.
    var deformationLimit: Float = 0.12
    /// Gain from impact speed to wobble velocity.
    var collisionExcitation: Float = 0.8

    /// Impacts squish the bubble, then it rebounds once. Resting contacts move at a few pt/s and
    /// never cross the threshold; below about 50 pt/s the squish feeds back into the contacts.
    ///
    /// In pt/s.
    var collisionExcitationThreshold: Float = 80

    /// Cap on the squash from one impact, as stretch amplitude.
    var collisionStretchLimit: Float = 0.1
    /// Gain from the acceleration of a bubble to its flattening.
    var accelerationExcitation: Float = 1.2
    /// Cap on the acceleration flattening, as stretch amplitude.
    var accelerationExcitationLimit: Float = 0.03

    /// Low-pass of the acceleration flattening, so it follows the motion and not each step.
    ///
    /// In seconds.
    var accelerationStretchTime: Float = 0.08

    /// Stretch along the launch direction a burst bubble is born with.
    var spawnStretch: Float = 0.08
    /// Largest stretch of the dragged seed along its motion.
    var dragStretch: Float = 0.1
    /// Seed speed in pt/s that gives the full drag stretch.
    var dragStretchSpeed: Float = 1500

    /// Speed of the pressure wave a pop sends to the other bubbles.
    ///
    /// In pt/s: a neighbour 100 pt away reacts about 70 ms after the pop.
    var popWaveSpeed: Float = 1500

    /// The film dents at the finger in the first frames of a pop: anticipation without delay.
    ///
    /// Wobble velocity kick, in stretch per second.
    var popDent: Float = 2.4

    /// Moves the nearest neighbours by about 10 pt once, then the pull brings them back.
    ///
    /// In pt/s at one radius from the pop, falling off with the square of the distance.
    var popWavePush: Float = 200

    /// Wobble velocity the pressure wave adds at one radius from the pop, falling off with the square
    /// of the distance.
    var popWaveStretch: Float = 2.5
}
