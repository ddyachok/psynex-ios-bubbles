//
//  BubbleID.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Index of a bubble inside the simulation storage.
nonisolated struct BubbleID: Hashable, Sendable {
    /// Position in ``BubbleSimulation/bodies``.
    let rawValue: Int
}
