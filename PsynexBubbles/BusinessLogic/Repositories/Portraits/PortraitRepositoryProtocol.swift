//
//  PortraitRepositoryProtocol.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import CoreGraphics

/// Supplies round, ready-to-draw pictures for the bubbles.
nonisolated protocol PortraitRepositoryProtocol: Sendable {
    /// One picture per person, in order. A missing portrait becomes a monogram.
    ///
    /// - Parameters:
    ///   - people: The people to draw, in bubble order.
    ///   - pixelDiameter: Side of the square image in pixels, screen scale included.
    func portraits(of people: [Person], pixelDiameter: Int) async -> [CGImage]

    /// A round mark with a short text.
    ///
    /// - Parameters:
    ///   - text: The text in the middle of the mark, such as «ти».
    ///   - pixelDiameter: Side of the square image in pixels, screen scale included.
    func mark(_ text: String, pixelDiameter: Int) async -> CGImage?
}
