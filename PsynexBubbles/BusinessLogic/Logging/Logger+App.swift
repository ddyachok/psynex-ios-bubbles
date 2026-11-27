//
//  Logger+App.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 27.11.2026.
//

import Foundation
import os

/// Areas of the app that write to the unified log.
nonisolated enum LogCategory: String {
    /// Haptics and audio in ``FeedbackEngine``.
    case feedback
    /// The thin-film model of the bubble surface.
    case film
}

nonisolated extension Logger {
    // MARK: - Properties(static)

    /// The bundle identifier, so the subsystem follows the project settings instead of a typed string.
    static let subsystem = Bundle.main.bundleIdentifier ?? "PsynexBubbles"

    // MARK: - Init

    /// A logger in the app's subsystem for one area of the app.
    init(category: LogCategory) {
        self.init(subsystem: Self.subsystem, category: category.rawValue)
    }
}

nonisolated extension OSSignposter {
    /// Intervals and events shown in the Points of Interest track of Instruments.
    static let pointsOfInterest = OSSignposter(subsystem: Logger.subsystem, category: .pointsOfInterest)
}
