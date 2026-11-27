//
//  ThinFilmTableTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd
import Testing
@testable import PsynexBubbles

@Suite("Thin Film Table")
struct ThinFilmTableTests {
    private static let sut = ThinFilmTable()

    @Test
    func testWhenThicknessIsZeroShouldBeBlack() {
        // Arrange
        let table = Self.sut

        // Act
        let color = table.color(thickness: 0, cosine: 1)

        // Assert
        #expect(color == .zero)
    }

    @Test
    func testWhenFilmIsThickShouldWashOutTowardsGrey() {
        // Arrange
        let table = Self.sut

        func averageSpread(_ thicknesses: StrideThrough<Float>) -> Float {
            let spreads = thicknesses.map { thickness in
                let color = table.color(thickness: thickness, cosine: 1)

                return color.max() - color.min()
            }

            return spreads.reduce(0, +) / Float(spreads.count)
        }

        // Act
        let thin = averageSpread(stride(from: 220, through: 400, by: 20))
        let thick = averageSpread(stride(from: 840, through: 1000, by: 20))

        // Assert
        #expect(thick < thin / 2)
    }

    @Test
    func testWhenFirstOrderThicknessGrowsShouldRunYellowMagentaBlueGreen() {
        // Arrange
        let table = Self.sut

        // Act
        let yellow = table.color(thickness: 140, cosine: 1)
        let magenta = table.color(thickness: 200, cosine: 1)
        let blue = table.color(thickness: 230, cosine: 1)
        let green = table.color(thickness: 290, cosine: 1)

        // Assert
        #expect(yellow.x > yellow.z && yellow.y > yellow.z)
        #expect(magenta.x > magenta.y && magenta.z > magenta.y)
        #expect(blue.z > blue.x && blue.z > blue.y)
        #expect(green.y > green.x && green.y > green.z)
    }

    @Test
    func testWhenBuiltShouldHaveFullSizeAndNoNegativeTexels() {
        // Arrange
        let table = Self.sut

        // Act
        let texels = table.texels

        // Assert
        #expect(texels.count == ThinFilmTable.width * ThinFilmTable.height)
        #expect(texels.allSatisfy { $0.min() >= 0 && $0.max() < 8 })
    }
}
