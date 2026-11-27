//
//  DeformationSpring.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// Exact solution of an underdamped spring over one fixed time step.
///
/// Used for the shape wobble of a bubble. The frequency follows Rayleigh–Lamb scaling,
/// `f ∝ R^-1.5`, so small bubbles wobble faster.
///
/// The update is the closed-form solution, not a numerical integration, so it is stable for any
/// step and the damping does not depend on the step rate. After Daniel Holden, "Spring-It-On":
/// https://theorangeduck.com/page/spring-roll-call and Ryan Juckett, "Damped Springs":
/// https://www.ryanjuckett.com/damped-springs/
nonisolated struct DeformationSpring: Sendable {
    // MARK: - Properties(static)

    /// Rayleigh–Lamb: the lowest shape mode of a bubble rings at f ∝ R^-3/2.
    /// Kornek et al. 2010, "Oscillations of soap bubbles": https://doi.org/10.1088/1367-2630/12/7/073031
    static let rayleighLambExponent: Float = 1.5

    /// Below this stretch the shape counts as round.
    static let roundness: Float = 0.0001

    // MARK: - Properties(public)

    /// Undamped angular frequency ω in radians per second; zero for a default spring.
    private(set) var angularFrequency: Float = 0

    // MARK: - Properties(private)

    /// `ζω`, the exponential decay rate in 1/s.
    private var damping: Float = 0
    /// `ω √(1 - ζ²)`, in radians per second.
    private var dampedFrequency: Float = 1
    /// `e^(-ζω dt)`, precomputed for the fixed step.
    private var decay: Float = 1
    /// `cos(ω_d dt)`, precomputed for the fixed step.
    private var cosine: Float = 1
    /// `sin(ω_d dt)`, precomputed for the fixed step.
    private var sine: Float = 0

    // MARK: - Init

    /// A spring with no stiffness: ``step(value:velocity:equilibrium:)`` leaves the value unchanged.
    init() {}

    /// Precomputes the step coefficients.
    ///
    /// - Parameters:
    ///   - frequency: Undamped frequency in hertz.
    ///   - dampingRatio: `ζ`, below 1 (underdamped).
    ///   - timeStep: The fixed step in seconds.
    init(frequency: Float, dampingRatio: Float, timeStep: Float) {
        angularFrequency = 2 * .pi * frequency
        damping = dampingRatio * angularFrequency
        dampedFrequency = angularFrequency * (1 - dampingRatio * dampingRatio).squareRoot()
        decay = exp(-damping * timeStep)
        cosine = cos(dampedFrequency * timeStep)
        sine = sin(dampedFrequency * timeStep)
    }

    // MARK: - Methods(static)

    /// Wobble frequency in hertz for a radius in points, after the `R^-3/2` law, clamped to the
    /// configured range.
    static func frequency(radius: Float, configuration: SimulationConfiguration) -> Float {
        let ratio = configuration.deformationReferenceRadius / max(radius, 1)
        let frequency = configuration.deformationReferenceFrequency * pow(ratio, Self.rayleighLambExponent)

        return min(max(frequency, configuration.deformationFrequencyRange.lowerBound), configuration.deformationFrequencyRange.upperBound)
    }

    /// Soft limit of the stretch amplitude. Applied to the drawn value only: applying it to the
    /// state every step would compound into extra, step-rate dependent damping.
    static func limited(_ value: SIMD2<Float>, to limit: Float) -> SIMD2<Float> {
        let amplitude = simd_length(value)

        guard amplitude > 0 else {
            return value
        }

        return value * (limit * tanh(amplitude / limit) / amplitude)
    }

    /// `exp(S)` of the traceless symmetric tensor as `(m00, m01, m11)`: a stretch that keeps the area.
    /// It maps the unit circle to the drawn outline of a bubble.
    static func matrix(_ value: SIMD2<Float>) -> SIMD3<Float> {
        let amplitude = simd_length(value)

        guard amplitude > Self.roundness else {
            return SIMD3(1, 0, 1)
        }

        let even = cosh(amplitude)
        let odd = sinh(amplitude) / amplitude

        return SIMD3(even + odd * value.x, odd * value.y, even - odd * value.x)
    }

    /// How far the outline of a unit bubble reaches along a unit direction.
    static func extent(of matrix: SIMD3<Float>, along direction: SIMD2<Float>) -> Float {
        let reach = SIMD2(
            matrix.x * direction.x + matrix.y * direction.y,
            matrix.y * direction.x + matrix.z * direction.y
        )

        return simd_length(reach)
    }

    /// Tensor components of a unit stretch along `direction`.
    static func axis(along direction: SIMD2<Float>) -> SIMD2<Float> {
        let length = simd_length(direction)

        guard length > 0 else {
            return .zero
        }

        let unit = direction / length

        return SIMD2(unit.x * unit.x - unit.y * unit.y, 2 * unit.x * unit.y)
    }

    // MARK: - Methods(public)

    /// Advances `value` and `velocity` by exactly one fixed step towards `equilibrium`.
    ///
    /// - Parameters:
    ///   - value: Stretch components, updated in place.
    ///   - velocity: Their rate of change per second, updated in place.
    ///   - equilibrium: Rest stretch for this step.
    func step(value: inout SIMD2<Float>, velocity: inout SIMD2<Float>, equilibrium: SIMD2<Float>) {
        let offset = value - equilibrium
        let sineTerm = (velocity + damping * offset) / dampedFrequency
        let velocityTerm = (damping * velocity + angularFrequency * angularFrequency * offset) / dampedFrequency

        value = equilibrium + decay * (offset * cosine + sineTerm * sine)
        velocity = decay * (velocity * cosine - velocityTerm * sine)
    }
}
