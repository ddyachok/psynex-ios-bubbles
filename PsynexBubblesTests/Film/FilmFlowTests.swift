//
//  FilmFlowTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd
import Testing
@testable import PsynexBubbles

@Suite("Film Flow")
struct FilmFlowTests {
    private enum TestData {
        static func patch() -> FilmPatch {
            var patch = FilmPatch()
            FilmFlow.seed(&patch, seed: 0.3)

            return patch
        }

        static func mean(_ patch: FilmPatch, where include: (SIMD2<Float>) -> Bool) -> Float {
            let cells = (0..<FilmPatch.count).filter { include(FilmFlow.point(of: $0)) }

            return cells.map { patch.thickness[$0] }.reduce(0, +) / Float(cells.count)
        }

        static func run(_ patch: inout FilmPatch, seconds: Float, velocity: (Float) -> SIMD2<Float> = { _ in .zero }) {
            var time: Float = 0
            var scratch = [Float](repeating: 0, count: FilmPatch.count)

            while time < seconds {
                let drive = FilmFlow.Drive(time: time, velocity: velocity(time), radius: 30, drain: SIMD2(0, 1))
                FilmFlow.step(&patch, scratch: &scratch, dt: 1 / 30, drive: drive)
                time += 1 / 30
            }
        }
    }

    @Test
    func testWhenFlowingShouldKeepFilmVolume() {
        // Arrange
        var sut = TestData.patch()
        let before = TestData.mean(sut) { simd_length($0) <= 1 }

        // Act
        TestData.run(&sut, seconds: 10)

        // Assert
        let after = TestData.mean(sut) { simd_length($0) <= 1 }
        #expect(abs(after - before) < 1)
    }

    @Test
    func testWhenDrainingShouldKeepTopThinnerThanBottom() {
        // Arrange
        var sut = TestData.patch()

        // Act
        TestData.run(&sut, seconds: 20)

        // Assert
        let top = TestData.mean(sut) { $0.y < -0.4 && simd_length($0) <= 1 }
        let bottom = TestData.mean(sut) { $0.y > 0.4 && simd_length($0) <= 1 }
        #expect(bottom > top * 1.3)
    }

    @Test
    func testWhenFlowingForAMinuteShouldKeepColoursAlive() {
        // Arrange
        var sut = TestData.patch()
        TestData.run(&sut, seconds: 60)
        let before = sut.thickness

        // Act
        TestData.run(&sut, seconds: 1)

        // Assert
        let mean = sut.thickness.reduce(0, +) / Float(FilmPatch.count)
        let spread = (sut.thickness.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(FilmPatch.count)).squareRoot()
        let change = zip(before, sut.thickness).map { abs($0 - $1) }.reduce(0, +) / Float(FilmPatch.count)
        #expect(spread > 90)
        #expect(change > 15)
    }

    @Test
    func testWhenBubbleIsFlungShouldSloshThenCalmDown() {
        // Arrange
        var sut = TestData.patch()

        // Act
        TestData.run(&sut, seconds: 0.2) { $0 < 0.1 ? .zero : SIMD2(600, 0) }
        let sloshing = simd_length(sut.slosh)
        TestData.run(&sut, seconds: 4) { _ in SIMD2(600, 0) }

        // Assert
        #expect(sloshing > 0.5)
        #expect(simd_length(sut.slosh) < 0.01)
    }

    @Test
    func testWhenSamplingCellCentreShouldReturnCellValue() {
        // Arrange
        let sut = TestData.patch()
        let index = 5 * FilmPatch.size + 7

        // Act
        let value = FilmFlow.sample(sut.thickness, at: FilmFlow.point(of: index))

        // Assert
        #expect(abs(value - sut.thickness[index]) < 0.01)
    }
}
