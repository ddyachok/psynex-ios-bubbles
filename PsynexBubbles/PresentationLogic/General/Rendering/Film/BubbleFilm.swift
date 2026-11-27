//
//  BubbleFilm.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import os
import SwiftUI

/// Scene-wide inputs of the film shader.
struct FilmScene {
    /// Scene clock in seconds; drives the fine flow of the film.
    var time: Float = 0
    /// Smoothed device tilt that moves the highlights and leans the drainage.
    var light = SIMD2<Float>.zero
    /// Lower tiers drop the fine flow octave and, at minimal, freeze the flow.
    var quality = QualityTier.full
    /// Whether the film colour comes from the lookup table or the analytic formula.
    var model = FilmModel.lookupTable
    /// Flips the rim line from darkening to brightening for a dark background.
    var isDark = false
}

/// Assembles the Metal film shader.
///
/// The shader runs as a SwiftUI `.colorEffect` over the film layer and reads per-bubble
/// numbers from ``FilmParameters``. The approach follows Apple's WWDC24 session
/// [Create custom visual effects with SwiftUI](https://developer.apple.com/videos/play/wwdc2024/10151/).
enum BubbleFilm {
    private enum Constants {
        /// 0 keeps the physical hue, 1 replaces it with the brand palette.
        static let brandGrade: Float = 0.25
    }

    /// Built once; a computed list made seven colours every frame.
    private static let palette: [Color] = [
        Color(.psynexAqua),
        Color(.psynexCyan),
        Color(.psynexBlue),
        Color(.psynexViolet),
        Color(.psynexMagenta),
        Color(.psynexPeach),
        Color(.psynexTangerine)
    ]

    /// Builds the film shader for one frame.
    ///
    /// The argument order mirrors the uniforms in `BubbleFilm.metal`; change both together.
    ///
    /// - Parameters:
    ///   - parameters: Per-bubble values from ``FilmParameters/values(for:)``, ``FilmParameters/stride`` floats each.
    ///   - thickness: Film thickness grids in nanometres, ``FilmPatch/count`` values per bubble.
    ///   - scene: Scene-wide inputs.
    ///   - table: The thin-film colour texture from ``FilmTableImage``.
    ///   - strategy: Picks the `bubbleFilmIndexed` (S3) or `bubbleFilmLoop` (S1) entry point.
    /// - Returns: A shader with colour dithering on, to hide banding in the soft gradients.
    static func shader(
        parameters: [Float],
        thickness: [Float],
        scene: FilmScene,
        table: Image,
        strategy: FilmStrategy = .indexed
    ) -> Shader {
        let function = ShaderFunction(
            library: .default,
            name: strategy == .loop ? "bubbleFilmLoop" : "bubbleFilmIndexed"
        )
        let gravity = FilmParameters.drainage(light: scene.light)
        let quality: Float = switch scene.quality {
        case .full:
            0

        case .reduced:
            1

        case .minimal:
            2
        }

        var shader = Shader(function: function, arguments: [
            .floatArray(parameters),
            .floatArray(thickness),
            // The minimal tier freezes the flow.
            .float(scene.quality == .minimal ? 0 : scene.time),
            .float2(scene.light.x, scene.light.y),
            .float2(gravity.x, gravity.y),
            .float(quality),
            .float(scene.model == .analytic ? 1 : 0),
            .float(Constants.brandGrade),
            .float(scene.isDark ? 1 : 0),
            .colorArray(palette),
            .image(table)
        ])
        shader.dithersColor = true

        return shader
    }

    /// Compiles the pipeline ahead of the first burst.
    ///
    /// Without this the first frame that uses the shader would stall on compilation.
    ///
    /// - Returns: `false` when the shader cannot be used.
    static func precompile(table: Image) async -> Bool {
        let parameters = [Float](repeating: 0, count: FilmParameters.stride)
        let thickness = [Float](repeating: FilmFlow.meanThickness, count: FilmPatch.count)
        let shader = shader(parameters: parameters, thickness: thickness, scene: FilmScene(), table: table)

        do {
            try await shader.compile(as: .colorEffect)

            return true
        }
        catch {
            Logger(category: .film).error("Film shader failed to compile: \(error)")

            return false
        }
    }
}
