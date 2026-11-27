//
//  TiltMapper.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// Turns the gravity vector into a shift of the cluster and of the highlights.
///
/// Sideways tilt is the gravity component along the screen's x axis. Forward and back tilt is the
/// pitch angle, measured from a reference that slowly follows the way the phone is held, so any
/// reading angle leaves the cluster centred and only a change of angle moves it. A phone lying
/// flat gives no tilt.
nonisolated struct TiltMapper: Sendable {
    // MARK: - Nested Types

    /// Result of one update.
    struct Output: Equatable, Sendable {
        /// Shift of the attractor in points.
        var offset = SIMD2<Float>.zero
        /// Smoothed tilt in screen axes, roughly -1...1.
        var light = SIMD2<Float>.zero
    }

    private enum Constants {
        /// Range of |gravity.z| over which the sideways tilt fades out as the phone lies flatter.
        static let flatness: ClosedRange<Float> = 0.85...0.98
        /// Tilt ignored as hand tremor: in g sideways, in radians (about 1.7°) for the pitch.
        static let deadZone: Float = 0.03
        /// Time constant of the tilt low-pass, in seconds.
        static let smoothingTime: Float = 0.25
        /// Tilt that reaches the offset limit: 0.4 g sideways, 0.35 rad (20°) of pitch.
        static let fullTilt = SIMD2<Float>(0.4, 0.35)
        /// Largest attractor shift as a share of the scene size, per axis.
        static let offsetLimitShare = SIMD2<Float>(0.22, 0.14)
        /// Seconds for the pitch reference to follow a new holding angle. A held tilt moves the
        /// cluster at once and drifts back over several seconds; a phone left on a table centres too.
        static let recentreTime: Float = 5
    }

    // MARK: - Properties(private)

    /// Pitch of the pose the phone is held in, in radians; follows it slowly. `nil` before the first sample.
    private var referencePitch: Float?
    /// Low-passed tilt, roughly -1...1.
    private var smoothed = SIMD2<Float>.zero

    // MARK: - Methods(static)

    /// The offset and light for a joystick position in -1...1, used when there is no motion sensor.
    static func virtual(_ tilt: SIMD2<Float>, sceneSize: SIMD2<Float>) -> Output {
        Output(offset: tilt * Constants.offsetLimitShare * sceneSize, light: tilt * Constants.fullTilt)
    }

    /// Angle in radians between the screen and the ground, around the screen's x axis.
    ///
    /// 0 when the phone lies face up, π/2 when it stands upright facing the user. Unlike gravity y,
    /// an angle changes at the same rate for the same turn of the wrist at any holding angle.
    static func pitch(of gravity: SIMD3<Float>) -> Float {
        atan2(-gravity.y, -gravity.z)
    }

    // MARK: - Methods(public)

    /// Maps one gravity sample to an attractor offset and a light direction.
    ///
    /// - Parameters:
    ///   - gravity: Unit gravity in device axes, or `nil` when motion is unavailable.
    ///   - dt: Time since the previous call, in seconds.
    ///   - sceneSize: Size of the scene in points.
    /// - Returns: The attractor offset in points and the smoothed tilt.
    mutating func update(gravity: SIMD3<Float>?, dt: Float, sceneSize: SIMD2<Float>) -> Output {
        let tilt = target(gravity: gravity, dt: dt)
        smoothed += (tilt - smoothed) * (1 - exp(-dt / Constants.smoothingTime))

        let limit = Constants.offsetLimitShare * sceneSize
        let offset = simd_clamp(smoothed / Constants.fullTilt * limit, -limit, limit)

        return Output(offset: offset, light: smoothed)
    }

    // MARK: - Methods(private)

    /// Tilt before smoothing: sideways from gravity x faded out as the phone lies flat, and the
    /// pitch change from the slowly following reference, with the dead zone removed.
    private mutating func target(gravity: SIMD3<Float>?, dt: Float) -> SIMD2<Float> {
        guard let gravity else {
            return .zero
        }

        // 1 when the phone lies on a table, where the cluster belongs in the middle.
        let flatness = simd_smoothstep(Constants.flatness.lowerBound, Constants.flatness.upperBound, abs(gravity.z))
        let pitch = Self.pitch(of: gravity)
        let reference = followReference(to: pitch, dt: dt)

        // Turning the top towards the user raises the pitch; the bubbles then roll down the screen.
        let raw = SIMD2(gravity.x * (1 - flatness), pitch - reference)
        let deadZone = SIMD2<Float>(repeating: Constants.deadZone)

        return raw - simd_clamp(raw, -deadZone, deadZone)
    }

    /// Moves the reference pitch slowly towards the current one.
    private mutating func followReference(to pitch: Float, dt: Float) -> Float {
        guard let previous = referencePitch else {
            referencePitch = pitch
            return pitch
        }

        let reference = previous + (pitch - previous) * (1 - exp(-dt / Constants.recentreTime))
        referencePitch = reference

        return reference
    }
}
