//
//  SeededGenerator.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// SplitMix64, a small fast generator: the same seed always produces the same scene, so a test
/// or a recorded video can be repeated exactly.
///
/// The constants are the published ones from Steele, Lea and Flood, "Fast Splittable Pseudorandom
/// Number Generators" (OOPSLA 2014): https://doi.org/10.1145/2714064.2660195 and
/// https://prng.di.unimi.it/splitmix64.c
nonisolated struct SeededGenerator: RandomNumberGenerator, Sendable {
    // MARK: - Nested Types

    private enum Constants {
        /// The golden ratio times 2^64: consecutive states spread evenly.
        static let increment: UInt64 = 0x9E37_79B9_7F4A_7C15
        static let firstMultiplier: UInt64 = 0xBF58_476D_1CE4_E5B9
        static let secondMultiplier: UInt64 = 0x94D0_49BB_1331_11EB
        /// A Float has 24 bits of precision, so the top 24 bits of the 64 make an exact unit value.
        static let mantissaBits = 24
    }

    // MARK: - Properties(private)

    private var state: UInt64

    // MARK: - Init

    /// Creates a generator that starts from `seed`. Equal seeds give equal sequences.
    init(seed: UInt64) {
        state = seed
    }

    // MARK: - Methods(public)

    /// The next 64 random bits.
    mutating func next() -> UInt64 {
        state &+= Constants.increment

        // Shift-xor-multiply rounds mix the bits; the shift sizes are part of the published algorithm.
        var value = state
        value = (value ^ (value >> 30)) &* Constants.firstMultiplier
        value = (value ^ (value >> 27)) &* Constants.secondMultiplier

        return value ^ (value >> 31)
    }

    /// A value spread evenly over `range`.
    mutating func next(in range: ClosedRange<Float>) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * nextUnit()
    }

    /// A value in `0..<1`.
    mutating func nextUnit() -> Float {
        Float(next() >> (UInt64.bitWidth - Constants.mantissaBits)) / Float(1 << Constants.mantissaBits)
    }
}
