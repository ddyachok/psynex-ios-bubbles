//
//  AccessibilitySettings.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// The system accessibility settings the scene reacts to, read from the SwiftUI environment.
struct AccessibilitySettings: Equatable {
    // MARK: - Properties(public)

    /// Reduce Motion; turns on the still mode.
    var isReduceMotionOn = false
    /// VoiceOver; turns on the still mode, because popping by touch cannot be done by ear.
    var isVoiceOverOn = false
    /// Switch Control; turns on the still mode for the same reason.
    var isSwitchControlOn = false
    /// Reduce Transparency; replaces the film with matte rings and the colour field with a solid canvas.
    var isReduceTransparencyOn = false
    /// Reduce Highlighting Effects (iOS 26.4); the highlight stops following the tilt.
    var isReduceHighlightingOn = false

    /// Whether any setting asks for the still mode.
    var prefersStill: Bool {
        isReduceMotionOn || isVoiceOverOn || isSwitchControlOn
    }
}
