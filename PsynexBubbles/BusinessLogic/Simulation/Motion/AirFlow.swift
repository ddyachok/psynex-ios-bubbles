//
//  AirFlow.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// Slow air currents the bubbles drift with.
///
/// The velocity is the curl of a stream function, so the field has no sources or sinks
/// and bubbles do not bunch up.
///
/// Curl noise after Bridson, Hourihan and Nordenstam,
/// ["Curl-Noise for Procedural Fluid Flow"](https://www.cs.ubc.ca/~rbridson/docs/bridson-siggraph2007-curlnoise.pdf)
/// (SIGGRAPH 2007).
/// Here the stream function is a sum of three travelling plane waves instead of a noise texture.
nonisolated struct AirFlow: Sendable {
    // MARK: - Nested Types

    /// One travelling plane wave of the stream function.
    private struct Wave: Sendable {
        /// Direction times wave number, in radians per point.
        var waveVector = SIMD2<Float>.zero
        /// Amplitude of the stream function in pt²/s; times the wave number it is the peak speed.
        var amplitude: Float = 0
        /// Angular frequency in radians per second.
        var frequency: Float = 0
        /// Starting phase in radians.
        var phase: Float = 0
    }

    private enum Constants {
        /// Wavelengths in screen widths: long, so neighbouring bubbles drift together.
        static let wavelengths: ClosedRange<Float> = 1.5...2.5
        /// Peak speed of one wave in points per second; three waves add up to 3–6 pt/s.
        static let speeds: ClosedRange<Float> = 1...2
        /// Angular frequencies in radians per second: one cycle takes 15 to 60 seconds.
        static let frequencies: ClosedRange<Float> = 0.1...0.4
    }

    // MARK: - Properties(private)

    /// Three waves are enough to hide the pattern; one or two read as stripes.
    private var waves = InlineArray<3, Wave>(repeating: Wave())

    // MARK: - Init

    /// Draws three random waves.
    ///
    /// - Parameters:
    ///   - width: Scene width in points; the wavelengths scale with it.
    ///   - generator: Source of randomness, advanced by the call.
    init(width: Float, generator: inout SeededGenerator) {
        for index in waves.indices {
            let wavelength = width * generator.next(in: Constants.wavelengths)
            let direction = 2 * Float.pi * generator.nextUnit()
            let waveNumber = 2 * Float.pi / max(wavelength, 1)
            let speed = generator.next(in: Constants.speeds)

            waves[index] = Wave(
                waveVector: waveNumber * SIMD2(cos(direction), sin(direction)),
                amplitude: speed / waveNumber,
                frequency: generator.next(in: Constants.frequencies),
                phase: 2 * Float.pi * generator.nextUnit()
            )
        }
    }

    // MARK: - Methods(public)

    /// Air velocity in pt/s at a point in scene points and a time in seconds.
    ///
    /// For the stream function `ψ = Σ A sin(k·p + ωt + φ)` the velocity is `(∂ψ/∂y, -∂ψ/∂x)`.
    func velocity(at point: SIMD2<Float>, time: Float) -> SIMD2<Float> {
        var velocity = SIMD2<Float>.zero

        for index in waves.indices {
            let wave = waves[index]
            let angle = simd_dot(wave.waveVector, point) + wave.frequency * time + wave.phase

            velocity += wave.amplitude * cos(angle) * SIMD2(wave.waveVector.y, -wave.waveVector.x)
        }

        return velocity
    }
}
