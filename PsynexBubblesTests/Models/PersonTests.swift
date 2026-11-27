//
//  PersonTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Testing
@testable import PsynexBubbles

@Suite("Person")
struct PersonTests {
    @Test
    func testCatalogWhenListedShouldGiveEveryPersonOwnPortrait() {
        // Arrange
        let names = Person.catalog.map(\.portraitName)

        // Act
        let unique = Set(names)

        // Assert
        #expect(unique.count == names.count)
    }

    @Test(arguments: [SIMD2<Float>(402, 874), SIMD2<Float>(1024, 1366)])
    func testBubbleCountWhenScreenIsLargeShouldNotExceedPeople(size: SIMD2<Float>) {
        // Arrange
        let layout = SimulationFactory.layout(size: size)

        // Act
        let count = layout.bubbleCount

        // Assert
        #expect(count <= Person.catalog.count)
    }
}
