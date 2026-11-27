//
//  QualityGovernor.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Picks the quality tier. Degrades at once and recovers only after a stable period.
///
/// Dropping late would overheat the phone; upgrading early would make the scene flap between tiers
/// at the edge of a thermal state.
nonisolated struct QualityGovernor: Sendable {
    // MARK: - Properties(static)

    /// Seconds a better tier must be wanted without a break before the scene upgrades.
    static let recoveryDelay: Double = 10

    // MARK: - Properties(public)

    /// The tier the scene should run at now.
    private(set) var tier = QualityTier.full

    // MARK: - Properties(private)

    /// The better tier waiting to be adopted, and the time in seconds it was first wanted.
    private var recoveryCandidate: (tier: QualityTier, since: Double)?
    /// `false` until the first update, which is adopted without delay.
    private var hasSample = false

    // MARK: - Methods(static)

    /// The tier the conditions call for, without hysteresis.
    ///
    /// Critical heat gives ``QualityTier/minimal``; serious heat or Low Power Mode gives
    /// ``QualityTier/reduced``.
    static func desiredTier(for conditions: DeviceConditions) -> QualityTier {
        if conditions.thermal == .critical {
            return .minimal
        }

        if conditions.thermal == .serious || conditions.isLowPowerModeEnabled {
            return .reduced
        }

        return .full
    }

    // MARK: - Methods(public)

    /// Feeds the latest conditions and returns the tier to use.
    ///
    /// A worse tier is adopted at once. A better tier is adopted only after it has been wanted for
    /// ``recoveryDelay`` seconds.
    ///
    /// - Parameters:
    ///   - conditions: The thermal state and Low Power Mode, after reviewer overrides.
    ///   - time: A monotonic time in seconds.
    /// - Returns: The tier after the update.
    @discardableResult
    mutating func update(_ conditions: DeviceConditions, at time: Double) -> QualityTier {
        let desired = Self.desiredTier(for: conditions)

        // The first sample describes the starting state, there is nothing to recover from.
        guard hasSample else {
            hasSample = true
            tier = desired
            recoveryCandidate = nil
            return tier
        }

        guard desired > tier else {
            hasSample = true
            tier = desired
            recoveryCandidate = nil
            return tier
        }

        guard let candidate = recoveryCandidate else {
            recoveryCandidate = (desired, time)
            return tier
        }

        guard candidate.tier == desired else {
            recoveryCandidate = (desired, time)
            return tier
        }

        if time - candidate.since >= Self.recoveryDelay {
            tier = desired
            recoveryCandidate = nil
        }

        return tier
    }
}
