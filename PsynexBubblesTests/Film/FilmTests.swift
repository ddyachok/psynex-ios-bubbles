//
//  FilmTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import CoreGraphics
import simd
import Testing
@testable import PsynexBubbles

@MainActor
@Suite("Film")
struct FilmTests {
    private enum TestData {
        static let sprite = BubbleSprite(
            center: SIMD2(100, 200),
            radius: 30,
            opacity: 1,
            seed: 0.4,
            deformation: SIMD2(0.1, -0.05),
            popAge: 0.05,
            popOrigin: SIMD2(0.5, 0)
        )
    }

    @Test
    func testWhenPackingSpriteShouldFillOneStride() {
        // Arrange
        var values: [Float] = []

        // Act
        FilmParameters.append(TestData.sprite, to: &values)

        // Assert
        #expect(values.count == FilmParameters.stride)
        #expect(values[0...2] == [100, 200, 30])
        #expect(values[8...10] == [0.05, 0.5, 0])
    }

    @Test
    func testWhenPackingShouldSendInverseOfDrawnStretch() {
        // Arrange
        var values: [Float] = []
        let drawn = DeformationSpring.matrix(TestData.sprite.deformation)

        // Act
        FilmParameters.append(TestData.sprite, to: &values)

        // Assert
        let identityX = drawn.x * values[3] + drawn.y * values[4]
        let identityY = drawn.y * values[4] + drawn.z * values[5]
        #expect(abs(identityX - 1) < 0.0001)
        #expect(abs(identityY - 1) < 0.0001)
    }

    @Test
    func testWhenMakingTableImageShouldMatchTableSize() async throws {
        // Arrange
        let size = (ThinFilmTable.width, ThinFilmTable.height)

        // Act
        let image = try #require(await FilmTableImage.make())

        // Assert
        #expect((image.width, image.height) == size)
    }

    @Test
    func testWhenShaderIsPrecompiledShouldSucceed() async throws {
        // Arrange
        let loader = SceneAssetsLoader(repository: PortraitRepository(tints: [.psynexAqua], markTint: .psynexBlue))

        // Act
        let assets = await loader.load()

        // Assert
        #expect(assets.filmTable != nil)
        #expect(assets.portraits.count == Person.catalog.count)
        #expect(assets.selfMark != nil)
    }

    @Test
    func testWhenPoppingShouldThrowDropletsOnlyForShortTime() {
        // Arrange
        var sprite = TestData.sprite
        var during = 0
        var after = 0

        // Act
        sprite.popAge = 0.1
        DropletField.forEach(of: sprite) { _ in during += 1 }
        sprite.popAge = 0.45
        DropletField.forEach(of: sprite) { _ in after += 1 }

        // Assert
        #expect(during > 0)
        #expect(after == 0)
    }
}
