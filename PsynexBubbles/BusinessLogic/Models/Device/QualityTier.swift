//
//  QualityTier.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// How much the scene is allowed to cost. Ordered from the cheapest to the richest.
nonisolated enum QualityTier: Int, Comparable, Sendable {
    /// Critical heat: 60 Hz and about a third of the bubbles.
    case minimal
    /// Serious heat or Low Power Mode: 60 Hz and about 60 % of the bubbles.
    case reduced
    /// Normal conditions: up to 120 Hz and every bubble.
    case full

    private enum Constants {
        /// Refresh ceiling in hertz at full quality, for ProMotion displays.
        static let fullFrameRate = 120
        /// Refresh ceiling in hertz for the cheaper tiers: half the frames, half the work.
        static let limitedFrameRate = 60
        /// Share of the starting bubbles kept when the phone is warm or in Low Power Mode.
        static let reducedShare = 0.6
        /// Fewest bubbles kept at the reduced tier, so the scene never looks empty.
        static let reducedMinimum = 12
        /// Share kept at the critical thermal state.
        static let minimalShare = 0.35
        /// Fewest bubbles kept at the minimal tier.
        static let minimalMinimum = 8
    }

    // MARK: - Properties(public)

    /// Highest display refresh rate the tier allows, in hertz.
    var frameRateCeiling: Int {
        self == .full ? Constants.fullFrameRate : Constants.limitedFrameRate
    }

    // MARK: - Methods(static)

    /// Orders tiers by cost, so `desired > tier` means an upgrade.
    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// A share of the bubbles, never below a minimum and never above what the scene started with.
    private static func share(_ share: Double, of count: Int, atLeast minimum: Int) -> Int {
        min(count, max(minimum, Int((Double(count) * share).rounded())))
    }

    // MARK: - Methods(public)

    /// Number of bubbles allowed on screen for a scene that started with `initialCount`.
    func budget(initialCount: Int) -> Int {
        switch self {
        case .full:
            initialCount
            
        case .reduced:
            Self.share(Constants.reducedShare, of: initialCount, atLeast: Constants.reducedMinimum)
            
        case .minimal:
            Self.share(Constants.minimalShare, of: initialCount, atLeast: Constants.minimalMinimum)
        }
    }
}
