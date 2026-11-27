//
//  PresentationMode.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// How the scene is shown, decided from the accessibility settings and the reviewer panel.
enum PresentationMode: CaseIterable {
    /// The full scene: the seed, the burst, popping and tilt.
    case interactive
    /// One still bubble with the start button. No simulation, display link or motion updates.
    /// Used with Reduce Motion, VoiceOver or Switch Control.
    case still
}
