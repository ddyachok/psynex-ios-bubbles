//
//  FilmParameters.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// How the film layer finds the bubble a pixel belongs to.
nonisolated enum FilmStrategy: CaseIterable, Sendable {
    /// S3: the layer colour encodes the index.
    case indexed
    /// S1: a loop over all bubbles per pixel.
    case loop
    /// S2: one filtered layer per bubble.
    case perBubble
    /// No film, the baseline of the comparison.
    case off
}

/// Where the film colour comes from.
nonisolated enum FilmModel: CaseIterable, Sendable {
    /// Samples the precomputed thin-film texture from ``FilmTableImage``; the default.
    case lookupTable
    /// Evaluates the interference formula per pixel; a reference for the table.
    case analytic
}

/// Per-bubble numbers the shader reads. The layout mirrors `film::shade` in `BubbleFilm.metal`.
nonisolated enum FilmParameters {
    // MARK: - Properties(static)

    /// Floats per bubble. Mirrors `film::stride` in `BubbleFilm.metal`.
    static let stride = 12
    /// Most bubbles on screen. Mirrors `film::capacity`, which the index encoding divides by.
    static let capacity = 40

    /// Radius of the area a popping bubble draws in, in bubble radii.
    static let popReach: Float = 1.2

    /// Margin around a whole bubble for anti-aliasing, in points.
    static let edgeMargin: Float = 1.5

    /// How strongly a sideways tilt leans the drainage.
    static let drainTilt: Float = 1.6

    // MARK: - Methods(static)

    /// Appends one sprite's ``stride`` floats: centre, radius, inverse stretch, seed, opacity,
    /// pop age (-1 while whole), pop origin and one padding value.
    ///
    /// The inverse stretch lets the shader map a pixel back onto a round unit disc.
    static func append(_ sprite: BubbleSprite, to values: inout [Float]) {
        let inverse = DeformationSpring.matrix(-sprite.deformation)

        // One value at a time: an array literal here would allocate a temporary array per bubble.
        values.append(sprite.center.x)
        values.append(sprite.center.y)
        values.append(sprite.radius)
        values.append(inverse.x)
        values.append(inverse.y)
        values.append(inverse.z)
        values.append(sprite.seed)
        values.append(sprite.opacity)
        values.append(sprite.popAge ?? -1)
        values.append(sprite.popOrigin.x)
        values.append(sprite.popOrigin.y)
        values.append(0)
    }

    /// The thickness grid of one sprite.
    ///
    /// Falls back to a flat grid at ``FilmFlow/meanThickness`` when the frame has no grid for `index`.
    static func thickness(at index: Int, in frame: BubbleFrame) -> [Float] {
        let start = index * FilmPatch.count
        let end = start + FilmPatch.count

        guard end <= frame.thickness.count else {
            return [Float](repeating: FilmFlow.meanThickness, count: FilmPatch.count)
        }

        return Array(frame.thickness[start..<end])
    }

    /// Packs every sprite of the frame into one array for the shader.
    static func values(for frame: BubbleFrame) -> [Float] {
        var values: [Float] = []
        values.reserveCapacity(frame.count * stride)

        for index in 0..<frame.count {
            append(frame.sprites[index], to: &values)
        }

        return values
    }

    /// Screen-space direction the film drains in. It leans with the tilt.
    static func drainage(light: SIMD2<Float>) -> SIMD2<Float> {
        simd_normalize(SIMD2(light.x * drainTilt, 1))
    }
}
