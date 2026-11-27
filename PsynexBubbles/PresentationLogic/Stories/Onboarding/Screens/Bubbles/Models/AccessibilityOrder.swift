//
//  AccessibilityOrder.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Sort priorities that make VoiceOver read the still mode as: the caption, the start button, then Skip.
enum AccessibilityOrder {
    /// «Інші відкриються згодом», read first.
    static let caption: Double = 3
    /// «Почати з себе».
    static let start: Double = 2
    /// «Пропустити», read last.
    static let skip: Double = 1
}
