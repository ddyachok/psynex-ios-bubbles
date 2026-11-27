//
//  Spacing.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 27.11.2026.
//

import CoreGraphics

/// Spacing and size tokens, on a 4 pt grid.
enum Spacing {
    /// 8 pt: padding inside compact overlays such as the performance HUD.
    static let extraSmall: CGFloat = 8
    /// 12 pt: gaps between items inside one group.
    static let small: CGFloat = 12
    /// 16 pt: the default gap and horizontal inset.
    static let medium: CGFloat = 16
    /// 24 pt: wider horizontal insets for centered text and buttons.
    static let large: CGFloat = 24
    /// 12 pt: the corner radius of material backgrounds.
    static let cornerRadius: CGFloat = 12
    /// The label inside a glass button; with the button's own padding the target is at least 44 pt.
    static let controlLabelHeight: CGFloat = 32
}
