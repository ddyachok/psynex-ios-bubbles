//
//  LocalizationTests.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Foundation
import Testing

@Suite("Localization")
struct LocalizationTests {
    @Test(arguments: ["uk", "en"])
    func testWhenAppIsBuiltShouldShipLanguage(language: String) {
        // Arrange
        let bundle = Bundle.main

        // Act
        let languages = bundle.localizations

        // Assert
        #expect(languages.contains(language))
    }
}
