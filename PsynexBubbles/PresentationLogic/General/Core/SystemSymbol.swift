//
//  SystemSymbol.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 27.11.2026.
//

import SwiftUI

/// SF Symbols the app uses, so no symbol name is typed as a raw string at a call site.
enum SystemSymbol: String {
    /// Opens the reviewer panel sheet with the scene's tuning controls.
    case reviewerPanel = "slider.horizontal.3"
    /// Runs the bubble scene again from the finished screen.
    case replay = "arrow.counterclockwise"
}

extension Image {
    /// Creates an image from a typed ``SystemSymbol`` instead of a raw symbol name.
    init(symbol: SystemSymbol) {
        self.init(systemName: symbol.rawValue)
    }
}

extension Label where Title == Text, Icon == Image {
    /// Creates a label with a localized title and a typed ``SystemSymbol`` icon.
    ///
    /// - Parameters:
    ///   - title: The localized title text.
    ///   - symbol: The SF Symbol shown as the icon.
    init(_ title: LocalizedStringResource, symbol: SystemSymbol) {
        self.init {
            Text(title)
        } icon: {
            Image(symbol: symbol)
        }
    }
}
