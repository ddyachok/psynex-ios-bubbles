//
//  BubbleSizeClass.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// One of the three bubble sizes. Drives the radius and later the pop pitch.
nonisolated enum BubbleSizeClass: CaseIterable, Sendable {
    /// 24 pt; the highest pop.
    case small
    /// 30 pt; the most common size.
    case medium
    /// 37 pt; the lowest pop.
    case large

    // MARK: - Properties(public)

    /// Radius on a 402 pt wide screen.
    ///
    /// In points. ``SceneLayout/radiusScale`` adapts it to other screen widths.
    var baseRadius: Float {
        switch self {
        case .small:
            24

        case .medium:
            30

        case .large:
            37
        }
    }

    /// How often the class appears, relative to the other two.
    var weight: Int {
        switch self {
        case .small:
            3

        case .medium:
            4

        case .large:
            2
        }
    }
}
