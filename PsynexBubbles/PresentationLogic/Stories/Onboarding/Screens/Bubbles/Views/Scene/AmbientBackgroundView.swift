//
//  AmbientBackgroundView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

private enum Constants {
    /// After the opening the slow breathing needs only 15 frames per second: its fastest part moves
    /// about 12 pt/s, under 1 pt per update on soft gradients. Each update is a full-screen shader
    /// pass of up to 4.6 ms on the GPU, measured at its slowest clock on iPhone 17.
    static let breathingInterval: TimeInterval = 1.0 / 15
    /// Seconds the opening bloom runs at the full display rate.
    static let openingDuration: TimeInterval = 2
    /// A time well past the opening, for the still picture under Reduce Motion.
    static let settledTime: Float = 10
}

/// The breathing colour field behind the scene, and the opening that radiates from the seed.
/// A separate view with its own clock, so it never redraws together with the bubbles.
///
/// The opening blooms the brand colours out of the seed, then settles into a slow breathing field. Drawn by the `ambientField` Metal shader
/// as a SwiftUI shader fill, after Apple's WWDC24 session
/// [Create custom visual effects with SwiftUI](https://developer.apple.com/videos/play/wwdc2024/10151/).
/// In the still mode the field is a still picture of the settled state; under Reduce Transparency
/// it is the plain canvas colour.
struct AmbientBackgroundView: View {
    // MARK: - Properties

    /// Changes each time the opening should play.
    let introID: Int

    /// Where the opening starts, in the coordinates of this view.
    let origin: CGPoint
    /// Shows the settled field without animating it.
    let isStill: Bool
    /// Replaces the field with the solid canvas.
    let isMatte: Bool

    /// When the current opening started; reset on every new ``introID``.
    @State private var start = Date.now

    @Environment(\.colorScheme)
    private var colorScheme

    /// Whether the opening still runs and needs the full display rate.
    ///
    /// State, not a computed check of the clock: nothing redraws this view when the opening ends,
    /// so a computed value kept the timeline at the full display rate for good.
    @State private var isOpening = true

    /// `false` until the shader has been compiled off the main thread. On the first launch after
    /// install the compile took about 75 ms; done during a frame, it stalled the opening.
    @State private var isShaderReady = false

    var body: some View {
        Group {
            // The first frame matches the launch screen exactly: only the canvas colour.
            if isMatte || !isShaderReady || (introID == 0 && !isStill) {
                Color(.canvas)
            }
            else {
                // The opening runs at the display rate; afterwards the slow breathing needs only 15 Hz.
                GeometryReader { proxy in
                    TimelineView(.animation(minimumInterval: isOpening ? nil : Constants.breathingInterval, paused: isStill)) { timeline in
                        Rectangle()
                            .fill(shader(elapsed: elapsed(at: timeline.date), size: proxy.size))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onChange(of: introID, initial: true) {
            start = .now
        }
        .task {
            // A compile error is not fatal: SwiftUI then compiles on first use, as it did before.
            try? await shader(elapsed: 0, size: .zero).compile(as: .shapeStyle)
            isShaderReady = true
        }
        .task(id: introID) {
            isOpening = true
            try? await Task.sleep(for: .seconds(Constants.openingDuration))

            if !Task.isCancelled {
                isOpening = false
            }
        }
    }

    // MARK: - Methods

    /// Seconds since the opening started, as the shader's clock.
    private func elapsed(at date: Date) -> Float {
        // The still mode never plays the opening, so it shows the settled field straight away.
        guard !isStill else {
            return Constants.settledTime
        }

        // Before the scene is laid out there is only the canvas, matching the launch screen.
        guard introID > 0 else {
            return 0
        }

        return Float(date.timeIntervalSince(start))
    }

    /// The argument order mirrors the uniforms of `ambientField` in `AmbientField.metal`; change both together.
    private func shader(elapsed: Float, size: CGSize) -> Shader {
        let isDark = colorScheme == .dark
        let fields = AmbientFieldParameters.values(
            elapsed: elapsed,
            size: SIMD2(Float(size.width), Float(size.height)),
            origin: SIMD2(Float(origin.x), Float(origin.y)),
            isDark: isDark
        )

        var shader = ShaderLibrary.ambientField(
            .boundingRect,
            .float(elapsed),
            .float2(origin),
            .float(isDark ? 1 : 0),
            .floatArray(fields),
            .colorArray([
                Color(.canvas),
                Color(.psynexCyan),
                Color(.psynexBlue),
                Color(.psynexViolet),
                Color(.psynexAqua),
                Color(.psynexBlue),
                Color(.psynexViolet),
                Color(.psynexMagenta),
                Color(.psynexTangerine)
            ])
        )
        shader.dithersColor = true

        return shader
    }
}
