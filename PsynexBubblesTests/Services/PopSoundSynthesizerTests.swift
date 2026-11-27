//
//  PopSoundSynthesizerTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Testing
@testable import PsynexBubbles

@Suite("Pop Sound Synthesizer")
struct PopSoundSynthesizerTests {
    @Test(arguments: BubbleSizeClass.allCases)
    func testWhenSynthesizingShouldHaveLengthPeakAndSoftStart(sizeClass: BubbleSizeClass) {
        // Arrange
        let sampleRate: Float = 48000

        // Act
        let samples = PopSoundSynthesizer.samples(for: sizeClass, sampleRate: sampleRate)

        // Assert
        let expected = Int((PopSoundSynthesizer.duration(of: sizeClass) * sampleRate).rounded())
        let peak = samples.map(abs).max() ?? 0
        #expect(samples.count == expected)
        #expect(abs(peak - 0.126) < 0.001)
        #expect(abs(samples[0]) < 0.02)
        #expect(abs(samples.last ?? 1) < peak * 0.01)
    }

    @Test
    func testWhenBubbleIsSmallerShouldSoundHigher() {
        // Arrange
        let sizes: [BubbleSizeClass] = [.small, .medium, .large]

        // Act
        let pitches = sizes.map(PopSoundSynthesizer.pitch(of:))

        // Assert
        #expect(pitches == pitches.sorted(by: >))
    }

    @Test
    func testWhenVariedShouldNotRepeatExactly() {
        // Arrange
        let first = PopSoundSynthesizer.samples(for: .medium, sampleRate: 48000, cents: -40, seed: 1)

        // Act
        let second = PopSoundSynthesizer.samples(for: .medium, sampleRate: 48000, cents: 40, seed: 2)

        // Assert
        #expect(first.count == second.count)
        #expect(first != second)
    }
}
