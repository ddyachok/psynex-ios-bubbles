//
//  FeedbackEngine.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import AVFoundation
import CoreHaptics
import os
import Synchronization

/// Owns the haptic and audio engines. Main only enqueues events; this actor plays them.
///
/// How a pop becomes a sound and a haptic, step by step:
///
/// 1. The simulation code on the main actor calls ``send(_:)``. It is `nonisolated` and only
///    yields the event into an `AsyncStream`, so a frame never waits for audio or haptics.
/// 2. The stream keeps only the newest 8 events. If the actor falls behind, for example while
///    the audio session starts, the oldest events are dropped instead of piling up and playing
///    late: a pop heard long after the touch is worse than no pop.
/// 3. ``run()`` drains the stream on this actor. The actor is the single owner of
///    `CHHapticEngine` and `AVAudioEngine`, so they are never touched from two threads at once,
///    and the work stays off the main actor.
/// 4. Both engines start lazily on `.prepare`, which is sent when a gesture begins. The first
///    pop has no start-up delay, and the audio session is never activated before the user
///    touches the screen. `.suspend` stops them again.
/// 5. For `.pop`, the haptic and the sound start in the same call, so they land together. The
///    haptic is one shared pattern, a crisp tap with a short soft tail. The sound is a short
///    buffer synthesized once, at start-up, by ``PopSoundSynthesizer``.
/// 6. Each size has six variants with the pitch spread over plus or minus 40 cents, and every
///    play adds a random gain of plus or minus 1.5 dB, so repeated pops do not sound like one
///    sample played again. Eight player voices are used in turn, so a fast series of pops does
///    not cut the previous one off.
/// 7. Pops less than 150 ms apart form a run. Each further pop in a run is 1 dB quieter, to at
///    most 4 dB, as the iOS keyboard does for fast typing, so a frantic series does not get loud. A
///    pop haptic needs at least 60 ms since the last pop, so taps do not blur into a buzz.
/// 8. The gaps are measured with `ContinuousClock`: it is monotonic and keeps counting while the
///    device sleeps, so a change of the wall-clock time cannot fake or break a run.
///
/// Pairing one haptic with one sound follows Apple's WWDC21 session "Practice audio haptic
/// design": https://developer.apple.com/videos/play/wwdc2021/10278/
actor FeedbackEngine: FeedbackServiceProtocol {
    // MARK: - Nested Types

    private enum Constants {
        /// Events kept while the actor is busy; older ones are dropped.
        static let bufferSize = 8
        /// Player nodes used in turn, so overlapping pops do not cut each other off.
        static let voices = 8
        /// Synthesized buffers per size class, each with its own pitch offset and noise.
        static let variants = 6
        /// Pitch spread between variants: enough that pops differ, not enough to sound like a toy.
        static let centsSpread: Float = 40
        /// Random gain change per pop, plus or minus this many decibels.
        static let gainSpread: Float = 1.5
        /// Share of the full stereo pan used, so a pop leans towards its side without jumping between ears.
        static let panSpread: Float = 0.3
        /// Pops closer together than this get quieter, as Apple's keyboard does for fast typing.
        static let runWindow = Duration.milliseconds(150)
        /// Decibels each further pop in a run is quieter than the one before.
        static let runStep: Float = 1
        /// The softening stops after this many pops in a run.
        static let runStepLimit = 4
        static let tapIntensity: Float = 0.6
        static let tapSharpness: Float = 0.8
        static let tailIntensity: Float = 0.3
        static let tailSharpness: Float = 0.3
        /// The soft tail starts just after the tap, so the two read as one event.
        static let tailDelay: TimeInterval = 0.008
        /// Length of the soft tail in seconds.
        static let tailDuration: TimeInterval = 0.04
        /// Shortest time between pop haptics; a pop closer than this plays its sound only.
        static let minimumHapticGap = Duration.milliseconds(60)
        static let settleIntensity: Float = 0.5
        static let settleSharpness: Float = 0.15
        static let tickIntensity: Float = 0.3
        static let tickSharpness: Float = 0.6
        static let grabIntensity: Float = 0.25
        static let grabSharpness: Float = 0.5
        static let burstIntensity: Float = 0.55
        static let burstSharpness: Float = 0.25
    }

    // MARK: - Properties(private)

    /// Where ``send(_:)`` yields events, or `nil` while ``run()`` is not running, so events are dropped.
    ///
    /// A `Mutex`, because ``send(_:)`` is nonisolated and runs on the caller's thread.
    private let continuation = Mutex<AsyncStream<FeedbackEvent>.Continuation?>(nil)
    private let logger = Logger(category: .feedback)

    /// Created on the first `.prepare`, then reused.
    private var haptics: CHHapticEngine?
    /// One player per pattern, built once, because building a pattern on every pop costs time.
    private var hapticPlayers: [String: any CHHapticPatternPlayer] = [:]
    /// When the previous pop played, to detect runs.
    private var lastPop: ContinuousClock.Instant?
    /// Pops in the current run after the first one; drives the run softening.
    private var runLength = 0
    /// Whether the haptic engine is started. The system may stop it at any time, see ``hapticsDidStop()``.
    private var isHapticsRunning = false
    /// Set after a failed start, so the engine is not retried on every event.
    private var hasHapticsFailed = false

    /// The audio graph: ``voices`` feed the main mixer.
    private let audio = AVAudioEngine()
    private var voices: [AVAudioPlayerNode] = []
    /// Synthesized pop variants per size class.
    private var buffers: [BubbleSizeClass: [AVAudioPCMBuffer]] = [:]
    /// Picks the variant and the gain spread. Seeded, so a session sounds the same each time.
    private var generator = SeededGenerator(seed: 0x5EED)
    /// Index of the voice the next pop uses, round robin.
    private var nextVoice = 0

    // MARK: - Methods(static)

    /// Converts a level in decibels to a linear gain: 20 dB is a factor of 10 in amplitude.
    private static func amplitude(decibels: Float) -> Float {
        pow(10, decibels / 20)
    }

    /// Copies mono samples into a PCM buffer in `format`.
    private static func buffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else {
            return nil
        }

        guard let channel = buffer.floatChannelData?[0] else {
            return nil
        }
        
        buffer.frameLength = AVAudioFrameCount(samples.count)
        
        for (index, sample) in samples.enumerated() {
            channel[index] = sample
        }
        
        return buffer
    }

    // MARK: - Methods(public)

    /// Yields the event to the running loop without waiting.
    ///
    /// Safe to call from any thread. Does nothing while ``run()`` is not active.
    nonisolated func send(_ event: FeedbackEvent) {
        _ = continuation.withLock { continuation in
            continuation?.yield(event)
        }
    }

    /// Creates the event stream and plays events until the calling task is cancelled, then stops the
    /// engines.
    func run() async {
        let (stream, continuation) = AsyncStream.makeStream(
            of: FeedbackEvent.self,
            bufferingPolicy: .bufferingNewest(Constants.bufferSize)
        )
        self.continuation.withLock { stored in
            stored = continuation
        }
        
        for await event in stream {
            handle(event)
        }
        
        self.continuation.withLock { stored in
            stored = nil
        }
        suspend()
    }

    // MARK: - Methods(private)

    /// Routes one event to its haptic, its sound or an engine action.
    private func handle(_ event: FeedbackEvent) {
        switch event {
        case .prepare:
            prepare()

        case .settle:
            // Haptics only: the audio session is not activated before the first gesture.
            playHaptic(intensity: Constants.settleIntensity, sharpness: Constants.settleSharpness)

        case .grab:
            playHaptic(intensity: Constants.grabIntensity, sharpness: Constants.grabSharpness)

        case .thresholdCrossed:
            playHaptic(intensity: Constants.tickIntensity, sharpness: Constants.tickSharpness)

        case .burst:
            playHaptic(intensity: Constants.burstIntensity, sharpness: Constants.burstSharpness)

        case .pop(let sizeClass, let pan):
            pop(sizeClass, pan: pan)

        case .suspend:
            suspend()
        }
    }

    /// Starts both engines ahead of the first pop.
    private func prepare() {
        prepareHaptics()
        prepareAudio()
    }

    /// Stops the haptic engine and pauses audio to save power. The next event starts them again.
    private func suspend() {
        haptics?.stop(completionHandler: nil)
        isHapticsRunning = false
        audio.pause()
    }

    /// Creates and starts the haptic engine if needed.
    ///
    /// Haptics-only mode and auto-shutdown let the system power the engine down between events.
    /// Core Haptics calls the reset and stopped handlers on its own queue, so they hop back onto the
    /// actor.
    private func prepareHaptics() {
        guard !hasHapticsFailed else {
            return
        }

        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            return
        }
        
        do {
            if haptics == nil {
                let engine = try CHHapticEngine()
                engine.playsHapticsOnly = true
                engine.isAutoShutdownEnabled = true
                engine.resetHandler = { @Sendable [weak self] in
                    Task {
                        await self?.hapticsDidReset()
                    }
                }
                engine.stoppedHandler = { @Sendable [weak self] _ in
                    Task {
                        await self?.hapticsDidStop()
                    }
                }
                haptics = engine
            }
            
            if !isHapticsRunning {
                try haptics?.start()
                isHapticsRunning = true
            }
        }
        catch {
            // Haptics are a nicety: without them the scene works the same.
            logger.error("Haptics unavailable: \(error)")
            hasHapticsFailed = true
        }
    }

    /// After a reset, for example when the haptic server restarts, every player is invalid, so they
    /// are dropped and the engine is started again.
    private func hapticsDidReset() {
        hapticPlayers = [:]
        isHapticsRunning = false
        prepareHaptics()
    }

    /// The system stopped the engine, for example after auto-shutdown or in the background.
    private func hapticsDidStop() {
        isHapticsRunning = false
    }

    /// Sound and haptic start in the same call, so they land together.
    ///
    /// Measures the gap since the previous pop to soften runs and to skip haptics that would come too
    /// close together.
    ///
    /// - Parameters:
    ///   - sizeClass: Picks the sound; the haptic is the same for every size.
    ///   - pan: Horizontal position on screen, from -1 on the left to 1 on the right.
    private func pop(_ sizeClass: BubbleSizeClass, pan: Float) {
        let now = ContinuousClock.now
        let gap = lastPop.map { last in
            now - last
        } ?? .seconds(1)
        let isRun = gap < Constants.runWindow
        let isHapticAllowed = gap >= Constants.minimumHapticGap
        runLength = isRun ? runLength + 1 : 0
        lastPop = now
        
        // The same pattern for every bubble, as the brief asks: a crisp tap with a short soft tail.
        if isHapticAllowed {
            playPopHaptic()
        }
        
        playSound(
            sizeClass,
            pan: pan,
            gainDecibels: -Float(min(runLength, Constants.runStepLimit)) * Constants.runStep
        )
    }

    /// Plays a single transient tap. Intensity and sharpness are Core Haptics values from 0 to 1.
    private func playHaptic(intensity: Float, sharpness: Float) {
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
            ],
            relativeTime: 0
        )
        
        play(key: "\(intensity)-\(sharpness)") {
            try CHHapticPattern(events: [event], parameters: [])
        }
    }

    /// Plays the pop pattern: a crisp transient, then 8 ms later a 40 ms continuous tail that fades out.
    private func playPopHaptic() {
        play(key: "pop") {
            let tap = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Constants.tapIntensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Constants.tapSharpness)
                ],
                relativeTime: 0
            )
            let tail = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Constants.tailIntensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Constants.tailSharpness)
                ],
                relativeTime: Constants.tailDelay,
                duration: Constants.tailDuration
            )
            let fade = CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [
                    CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 1),
                    CHHapticParameterCurve.ControlPoint(relativeTime: Constants.tailDuration, value: 0)
                ],
                relativeTime: Constants.tailDelay
            )
            
            return try CHHapticPattern(events: [tap, tail], parameterCurves: [fade])
        }
    }

    /// Starts the cached player for `key`, building it from `pattern` the first time.
    private func play(key: String, pattern: () throws -> CHHapticPattern) {
        prepareHaptics()
        
        guard isHapticsRunning else {
            return
        }

        guard let haptics else {
            return
        }
        
        do {
            if hapticPlayers[key] == nil {
                hapticPlayers[key] = try haptics.makePlayer(with: pattern())
            }
            
            try hapticPlayers[key]?.start(atTime: CHHapticTimeImmediate)
        }
        catch {
            logger.error("Haptic failed: \(error)")
        }
    }

    /// Activates an ambient audio session, builds the voices once and starts the engine.
    private func prepareAudio() {
        do {
            if voices.isEmpty {
                // Ambient: mixes with the user's music and stays silent in silent mode.
                try AVAudioSession.sharedInstance().setCategory(.ambient)
                try AVAudioSession.sharedInstance().setActive(true)
                buildVoices()
            }
            
            if !audio.isRunning {
                try audio.start()
            }
        }
        catch {
            logger.error("Audio unavailable: \(error)")
        }
    }

    /// Synthesizes every pop variant at the output sample rate and attaches the voices.
    ///
    /// Variants spread evenly from -40 to +40 cents, each with its own noise seed. Synthesizing at the
    /// hardware rate means the mixer does not have to resample the buffers.
    private func buildVoices() {
        let sampleRate = audio.outputNode.outputFormat(forBus: 0).sampleRate
        
        guard sampleRate > 0 else {
            return
        }

        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            return
        }
        
        for sizeClass in BubbleSizeClass.allCases {
            buffers[sizeClass] = (0..<Constants.variants).compactMap { variant in
                let share = Float(variant) / Float(Constants.variants - 1) * 2 - 1
                let samples = PopSoundSynthesizer.samples(
                    for: sizeClass,
                    sampleRate: Float(sampleRate),
                    cents: share * Constants.centsSpread,
                    seed: UInt64(variant + 1)
                )
                
                return Self.buffer(samples, format: format)
            }
        }
        
        // Several voices, so fast pops in a row are not cut off.
        for _ in 0..<Constants.voices {
            let voice = AVAudioPlayerNode()
            audio.attach(voice)
            audio.connect(voice, to: audio.mainMixerNode, format: format)
            voices.append(voice)
        }
    }

    /// Plays a random variant of the size on the next voice.
    ///
    /// `.interrupts` replaces whatever that voice still plays, which only happens after more pops in
    /// quick succession than there are voices.
    ///
    /// - Parameters:
    ///   - sizeClass: Picks the set of variants.
    ///   - pan: Horizontal position from -1 to 1, narrowed by the pan spread.
    ///   - gainDecibels: Run softening, zero or negative, before the random spread is added.
    private func playSound(_ sizeClass: BubbleSizeClass, pan: Float, gainDecibels: Float) {
        prepareAudio()
        
        guard audio.isRunning else {
            return
        }

        guard !voices.isEmpty else {
            return
        }

        guard let variants = buffers[sizeClass] else {
            return
        }

        guard !variants.isEmpty else {
            return
        }
        
        let buffer = variants[Int(generator.nextUnit() * Float(variants.count)) % variants.count]
        let spread = (2 * generator.nextUnit() - 1) * Constants.gainSpread
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.volume = Self.amplitude(decibels: gainDecibels + spread)
        voice.pan = max(-1, min(1, pan)) * Constants.panSpread
        voice.scheduleBuffer(buffer, at: nil, options: .interrupts)
        
        if !voice.isPlaying {
            voice.play()
        }
    }
}
