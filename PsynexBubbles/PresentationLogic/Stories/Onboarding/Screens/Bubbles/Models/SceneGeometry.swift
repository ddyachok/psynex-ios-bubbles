//
//  SceneGeometry.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import CoreGraphics

/// Measurements collected from the view tree before the scene layout is known.
struct SceneGeometry: Equatable {
    /// The full scene size, in points (pt).
    var size = CGSize.zero
    /// The safe area in screen coordinates.
    var safeArea = CGRect.zero
    /// The Skip button frame in screen coordinates; bubbles stay clear of it.
    var skipButton = CGRect.zero
    /// The reviewer button frame in screen coordinates; bubbles stay clear of it.
    var reviewerButton = CGRect.zero

    /// The layout for the simulation, or `nil` until the size and the safe area are measured.
    ///
    /// Empty button frames are left out of the exclusion zones.
    var layout: SceneLayout? {
        guard size.width > 0 else {
            return nil
        }

        guard safeArea.height > 0 else {
            return nil
        }

        let exclusions = [skipButton, reviewerButton]
            .filter { rect in
                !rect.isEmpty
            }
            .map { rect in
                SceneRect(minimum: rect.origin.vector, maximum: CGPoint(x: rect.maxX, y: rect.maxY).vector)
            }

        return SceneLayout(
            size: size.vector,
            safeTop: Float(safeArea.minY),
            safeBottom: Float(size.height - safeArea.maxY),
            exclusions: exclusions
        )
    }
}
