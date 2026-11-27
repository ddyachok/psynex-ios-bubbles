//
//  StillBubble.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// The single bubble of the still mode: the last bubble of the finale, frozen in place.
///
/// Built once, without a simulation. The film is seeded and then run for a few seconds, so the
/// frozen colours show the drifting bands of a living film rather than a flat drained gradient.
nonisolated enum StillBubble {
    // MARK: - Nested Types

    private enum Constants {
        /// The bubble centre sits this share of the screen height from the top, leaving room for the caption.
        static let centreHeightShare: Float = 0.42
        /// Seconds of film flow run before freezing, enough for the convection cells to form.
        static let filmWarmUp: Float = 3
        /// The film step used for the warm-up, in seconds; the same 30 Hz the scene uses.
        static let filmStep: Float = 1.0 / 30
        /// Long past the portrait-to-mark cross-fade, so the bubble shows only the "you" mark.
        static let finaleAge: Float = 10
    }

    // MARK: - Methods(static)

    /// A frame holding the one still bubble, centred in the content area.
    ///
    /// - Parameters:
    ///   - layout: The measured scene.
    ///   - seed: A value in 0..<1 that varies the film pattern.
    static func frame(in layout: SceneLayout, seed: Float) -> BubbleFrame {
        let radius = layout.size.x * SimulationConfiguration().finaleRadiusShare
        let content = layout.contentRect
        let centre = SIMD2(
            (content.minimum.x + content.maximum.x) / 2,
            layout.size.y * Constants.centreHeightShare
        )

        var frame = BubbleFrame()
        frame.time = Constants.filmWarmUp
        frame.finaleAge = Constants.finaleAge
        frame.append(
            BubbleSprite(
                kind: .person,
                center: centre,
                radius: radius,
                opacity: 1,
                seed: seed,
                isLast: true
            )
        )
        frame.appendFilm(film(radius: radius, seed: seed))

        return frame
    }

    // MARK: - Methods(private)

    private static func film(radius: Float, seed: Float) -> FilmPatch {
        var patch = FilmPatch()
        var scratch = [Float](repeating: 0, count: FilmPatch.count)
        FilmFlow.seed(&patch, seed: seed)

        var time: Float = 0

        while time < Constants.filmWarmUp {
            FilmFlow.step(
                &patch,
                scratch: &scratch,
                dt: Constants.filmStep,
                drive: FilmFlow.Drive(time: time, velocity: .zero, radius: radius, drain: SIMD2(0, 1))
            )
            time += Constants.filmStep
        }

        return patch
    }
}
