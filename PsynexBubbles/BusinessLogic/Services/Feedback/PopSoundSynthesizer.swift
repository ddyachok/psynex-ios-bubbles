//
//  PopSoundSynthesizer.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Foundation

/// The pop as samples, in three layers.
///
/// A real soap-film pop is a click of about 4 ms from the retracting film. On a phone speaker a
/// bare click reads as a tick, so it is layered as sound designers do: a short click, a tonal
/// body that gives it pitch and size, and a little air. Each call can vary pitch and seed, so no
/// two pops are identical.
///
/// How ``samples(for:sampleRate:cents:seed:)`` builds one pop, sample by sample over 60 ms:
///
/// 1. Click. White noise through a 3 kHz high-pass filter, so only the crisp top remains, shaped
///    by a 0.2 ms attack and a 2 ms linear decay. This is the rupture itself.
/// 2. Tonal body. A sine at the size's pitch, higher for smaller bubbles, that glides up 8 % over
///    its length like a closing cavity. A 1 ms attack keeps it from clicking on its own, and an
///    exponential decay with a 15 ms time constant makes it a short "plip", not a beep.
/// 3. Air. Noise through a band-pass filter centred 1.6 times above the body pitch, with a 1 ms
///    attack and a 20 ms linear decay. Above the body, it adds breath without masking the pitch.
///
/// An envelope is the loudness curve of a layer over time: a quick rise (attack), then a fall
/// (decay). The filters are biquads, two-pole recursive filters cheap enough to run per sample;
/// see `Biquad`. The mix fades out over the last 4 ms, so the buffer ends at silence.
///
/// Last, the mix is normalised so its peak is exactly -18 dBFS. Random noise gives every variant
/// a different raw peak; normalising gives every variant and every size the same loudness ceiling,
/// so the pitch, not the level, tells the sizes apart, and nothing can clip.
///
/// Background on how a soap film sounds when it bursts: Bussonnière et al., "Universal Behavior
/// of Bursting Soap Bubbles", https://arxiv.org/abs/1810.05599
nonisolated enum PopSoundSynthesizer {
    private enum Constants {
        /// Length of the click in seconds.
        static let clickDuration: Float = 0.002
        /// Linear gain of the click, before the make-up gain.
        static let clickLevel: Float = 0.1
        /// Length of the whole pop in seconds; the body is the longest layer.
        static let bodyDuration: Float = 0.06
        /// Rise time of the body in seconds.
        static let bodyAttack: Float = 0.001
        /// Time constant of the body's exponential decay, in seconds.
        static let bodyDecay: Float = 0.015
        /// The body glides up by this share of its pitch, like a closing cavity.
        static let bodyGlide: Float = 0.08
        /// Linear gain of the body.
        static let bodyLevel: Float = 0.079
        /// Length of the air layer in seconds.
        static let airDuration: Float = 0.02
        /// About 8 dB under the body.
        static let airLevel: Float = 0.03
        /// Seconds of the final fade to silence.
        static let fadeOut: Float = 0.004
        /// -18 dBFS: quiet next to the user's own audio.
        static let peak: Float = 0.126
        /// Rise time of the click in seconds.
        static let clickAttack: Float = 0.0002
        /// The click is high-passed so it stays a click and does not add body.
        static let clickCutoff: Float = 3000
        /// The air band sits above the body pitch, so the two do not mask each other.
        static let airPitchRatio: Float = 1.6
        /// Q of the air band-pass: a band a little over one octave wide.
        static let airQuality: Float = 1.2
        /// Rise time of the air layer in seconds.
        static let airAttack: Float = 0.001
        /// Raw noise is quieter than a full-scale sine, so the noise layers get make-up gain.
        static let clickMakeUp: Float = 8
        static let airMakeUp: Float = 4
        /// 100 cents make a semitone, 12 semitones an octave.
        static let centsPerOctave: Float = 1200
    }

    /// Length of a pop in seconds.
    ///
    /// The same for every size today; kept per size so the sound can change without touching callers.
    static func duration(of sizeClass: BubbleSizeClass) -> Float {
        Constants.bodyDuration
    }

    /// Pitch of the tonal body. Smaller bubbles sound higher.
    /// In hertz.
    static func pitch(of sizeClass: BubbleSizeClass) -> Float {
        switch sizeClass {
        case .small:
            2900

        case .medium:
            2000

        case .large:
            1300
        }
    }

    /// Synthesizes one pop as mono samples, normalised to a peak of -18 dBFS.
    ///
    /// - Parameter sizeClass: Picks the pitch of the body.
    /// - Parameter sampleRate: Output rate in hertz; pass the hardware rate.
    /// - Parameter cents: Pitch offset for variation between plays, in cents (100 cents is a semitone).
    /// - Parameter seed: Seed of the noise; give each variant its own.
    /// - Returns: One pop, `bodyDuration × sampleRate` samples long.
    static func samples(
        for sizeClass: BubbleSizeClass,
        sampleRate: Float,
        cents: Float = 0,
        seed: UInt64 = 1
    ) -> [Float] {
        let count = Int((Constants.bodyDuration * sampleRate).rounded())
        let frequency = pitch(of: sizeClass) * pow(2, cents / Constants.centsPerOctave)
        let highPass = Biquad.highPass(cutoff: Constants.clickCutoff, sampleRate: sampleRate)
        let bandPass = Biquad.bandPass(
            centre: frequency * Constants.airPitchRatio,
            quality: Constants.airQuality,
            sampleRate: sampleRate
        )
        var generator = SeededGenerator(seed: seed)
        var clickState = Biquad.State()
        var airState = Biquad.State()
        var phase: Float = 0
        var samples = [Float]()
        samples.reserveCapacity(count)

        for index in 0..<count {
            let time = Float(index) / sampleRate

            let clickNoise = 2 * generator.nextUnit() - 1
            let click = highPass.process(clickNoise, state: &clickState)
                * envelope(time, attack: Constants.clickAttack, length: Constants.clickDuration)

            let glide = 1 + Constants.bodyGlide * min(time / Constants.bodyDuration, 1)
            phase += 2 * .pi * frequency * glide / sampleRate
            let body = sin(phase) * min(time / Constants.bodyAttack, 1) * exp(-time / Constants.bodyDecay)

            let airNoise = 2 * generator.nextUnit() - 1
            let air = bandPass.process(airNoise, state: &airState)
                * envelope(time, attack: Constants.airAttack, length: Constants.airDuration)

            let fade = min((Constants.bodyDuration - time) / Constants.fadeOut, 1)
            let mix = click * Constants.clickLevel * Constants.clickMakeUp
                + body * Constants.bodyLevel
                + air * Constants.airLevel * Constants.airMakeUp
            samples.append(mix * fade)
        }

        let peak = samples.reduce(0) { peak, sample in
            max(peak, abs(sample))
        }

        guard peak > 0 else {
            return samples
        }

        return samples.map { sample in
            sample * Constants.peak / peak
        }
    }

    /// A linear rise to 1 over `attack`, then a linear fall to 0 at `length`, and silence after.
    ///
    /// All times are in seconds.
    private static func envelope(_ time: Float, attack: Float, length: Float) -> Float {
        guard time < length else {
            return 0
        }

        return min(time / attack, 1) * (1 - time / length)
    }
}

/// Second-order (biquad) filters from Robert Bristow-Johnson's Audio EQ Cookbook:
/// https://www.w3.org/TR/audio-eq-cookbook/
///
/// Direct form I: each output mixes the current input with the last two inputs and outputs, so a
/// filter costs five multiplications per sample.
private nonisolated struct Biquad {
    // MARK: - Nested Types

    /// The last two inputs and outputs. Kept outside the filter, so one filter can run on several signals.
    struct State {
        /// The previous input.
        var input1: Float = 0
        /// The input two samples back.
        var input2: Float = 0
        /// The previous output.
        var output1: Float = 0
        /// The output two samples back.
        var output2: Float = 0
    }

    // MARK: - Properties(static)

    /// 1/√2: the flattest pass band, no resonant bump at the cutoff.
    private static let butterworthQuality: Float = 0.707

    /// Keeps the centre below the Nyquist frequency (half the sample rate), where the filter breaks down.
    private static let nyquistGuard: Float = 0.45

    // MARK: - Properties(private)

    /// `b0 / a0` in the cookbook's notation.
    private let feedforward0: Float
    /// `b1 / a0`.
    private let feedforward1: Float
    /// `b2 / a0`.
    private let feedforward2: Float
    /// `a1 / a0`.
    private let feedback1: Float
    /// `a2 / a0`.
    private let feedback2: Float

    // MARK: - Init

    /// Divides the cookbook coefficients by `a0` once, so ``process(_:state:)`` needs no division.
    private init(feedforward: (Float, Float, Float), feedback: (Float, Float, Float)) {
        feedforward0 = feedforward.0 / feedback.0
        feedforward1 = feedforward.1 / feedback.0
        feedforward2 = feedforward.2 / feedback.0
        feedback1 = feedback.1 / feedback.0
        feedback2 = feedback.2 / feedback.0
    }

    // MARK: - Methods(static)

    /// Second-order Butterworth high-pass.
    ///
    /// - Parameters:
    ///   - cutoff: The -3 dB frequency in hertz.
    ///   - sampleRate: In hertz.
    static func highPass(cutoff: Float, sampleRate: Float) -> Self {
        let omega = 2 * Float.pi * cutoff / sampleRate
        let alpha = sin(omega) / (2 * butterworthQuality)
        let cosine = cos(omega)

        return Self(
            feedforward: ((1 + cosine) / 2, -(1 + cosine), (1 + cosine) / 2),
            feedback: (1 + alpha, -2 * cosine, 1 - alpha)
        )
    }

    /// Second-order band-pass around `centre`.
    ///
    /// Constant peak gain.
    ///
    /// - Parameters:
    ///   - centre: Centre frequency in hertz, kept below the Nyquist frequency.
    ///   - quality: Q; higher is narrower.
    ///   - sampleRate: In hertz.
    static func bandPass(centre: Float, quality: Float, sampleRate: Float) -> Self {
        let omega = 2 * Float.pi * min(centre, sampleRate * nyquistGuard) / sampleRate
        let alpha = sin(omega) / (2 * quality)

        return Self(feedforward: (alpha, 0, -alpha), feedback: (1 + alpha, -2 * cos(omega), 1 - alpha))
    }

    // MARK: - Methods(public)

    /// Filters one sample and advances `state`.
    func process(_ input: Float, state: inout State) -> Float {
        let output = feedforward0 * input + feedforward1 * state.input1 + feedforward2 * state.input2
            - feedback1 * state.output1 - feedback2 * state.output2
        state.input2 = state.input1
        state.input1 = input
        state.output2 = state.output1
        state.output1 = output

        return output
    }
}
