//
//  StillBubbleTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Testing
@testable import PsynexBubbles

@Suite("Still Bubble")
struct StillBubbleTests {
    @Test
    func testFrameWhenBuiltShouldHoldOneLastBubbleWithLivingFilm() throws {
        // Arrange
        let layout = SimulationFactory.layout()

        // Act
        let frame = StillBubble.frame(in: layout, seed: 0.3)

        // Assert
        #expect(frame.count == 1)
        #expect(frame.sprites[0].isLast)
        #expect(frame.sprites[0].opacity == 1)
        #expect(frame.thickness.count == FilmPatch.count)

        let thinnest = try #require(frame.thickness.min())
        let thickest = try #require(frame.thickness.max())
        #expect(thickest - thinnest > 100)
    }
}
