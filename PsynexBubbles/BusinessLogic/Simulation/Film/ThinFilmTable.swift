//
//  ThinFilmTable.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// Colour of a soap film by thickness and viewing angle, computed from physics at launch.
///
/// For every texel the Airy reflectance of air / film / air is integrated against the CIE 1931
/// colour matching functions (Wyman–Sloan–Shirley fit) under D65, and divided by the incoherent
/// average reflectance. A texel therefore holds hue and relative brightness, and the shader
/// multiplies it by Fresnel.
nonisolated struct ThinFilmTable: Sendable {
    // MARK: - Nested Types

    /// One asymmetric Gaussian of the colour matching fit; the curve is wider on one side.
    private struct Lobe {
        /// Peak height of the lobe.
        let weight: Float
        /// Peak wavelength in nanometres.
        let mean: Float
        /// Standard deviation in nanometres below the peak.
        let widthBelow: Float
        /// Standard deviation in nanometres above the peak.
        let widthAbove: Float

        /// Height of the lobe at a wavelength in nanometres.
        func value(at wavelength: Float) -> Float {
            let distance = (wavelength - mean) / (wavelength < mean ? widthBelow : widthAbove)

            return weight * exp(-distance * distance / 2)
        }
    }

    private enum Constants {
        /// The visible spectrum, sampled every 10 nm like the CIE tables.
        static let firstWavelength: Float = 380
        static let wavelengthStep: Float = 10

        /// CIE XYZ to linear sRGB (D65 white), IEC 61966-2-1:
        /// http://www.brucelindbloom.com/index.html?Eqn_RGB_XYZ_Matrix.html
        static let xyzToLinearSRGB = float3x3(rows: [
            SIMD3(3.2406, -1.5372, -0.4986),
            SIMD3(-0.9689, 1.8758, 0.0415),
            SIMD3(0.0557, -0.2040, 1.0570)
        ])

        // Lobes of the Wyman–Sloan–Shirley fit, in nanometres, as published in the paper's table 1.
        static let xLobes = [
            Lobe(weight: 1.056, mean: 599.8, widthBelow: 37.9, widthAbove: 31.0),
            Lobe(weight: 0.362, mean: 442.0, widthBelow: 16.0, widthAbove: 26.7),
            Lobe(weight: -0.065, mean: 501.1, widthBelow: 20.4, widthAbove: 26.2)
        ]
        static let yLobes = [
            Lobe(weight: 0.821, mean: 568.8, widthBelow: 46.9, widthAbove: 40.5),
            Lobe(weight: 0.286, mean: 530.9, widthBelow: 16.3, widthAbove: 31.1)
        ]
        static let zLobes = [
            Lobe(weight: 1.217, mean: 437.0, widthBelow: 11.8, widthAbove: 36.0),
            Lobe(weight: 0.681, mean: 459.0, widthBelow: 26.0, widthAbove: 13.8)
        ]
    }

    // MARK: - Properties(static)

    /// Number of thickness steps.
    static let width = 256
    /// Number of angle steps.
    static let height = 16
    /// Film thicknesses covered by the columns, in nanometres.
    static let thicknessRange: ClosedRange<Float> = 0...1000
    /// Cosines of the viewing angle covered by the rows. Stops short of 0, where the film is seen edge-on.
    static let cosineRange: ClosedRange<Float> = 0.05...1
    /// Refractive index of soapy water.
    private static let filmIndex: Float = 1.33

    /// CIE standard illuminant D65 (average daylight) from 380 to 780 nm in 10 nm steps, from the
    /// CIE table: https://cie.co.at/datatable/cie-standard-illuminant-d65
    private static let daylight: [Float] = [
        49.9755, 54.6482, 82.7549, 91.486, 93.4318, 86.6823, 104.865, 117.008, 117.812, 114.861,
        115.923, 108.811, 109.354, 107.802, 104.79, 107.689, 104.405, 104.046, 100.0, 96.3342,
        95.788, 88.6856, 90.0062, 89.5991, 87.6987, 83.2886, 83.6992, 80.0268, 80.2146, 82.2778,
        78.2842, 69.7213, 71.6091, 74.349, 61.604, 69.8856, 75.087, 63.5927, 46.4182, 66.8054,
        63.3828
    ]

    // MARK: - Properties(public)

    /// Linear sRGB texels in rows of equal viewing angle.
    let texels: [SIMD3<Float>]

    // MARK: - Init

    /// Builds every texel: about 168 000 spectral samples, so build the table once and share it.
    init() {
        let spectrum = Self.makeSpectrum()
        var texels: [SIMD3<Float>] = []
        texels.reserveCapacity(Self.width * Self.height)

        for row in 0..<Self.height {
            let cosine = Self.value(in: Self.cosineRange, step: row, of: Self.height)

            for column in 0..<Self.width {
                let thickness = Self.value(in: Self.thicknessRange, step: column, of: Self.width)
                texels.append(Self.color(thickness: thickness, cosine: cosine, spectrum: spectrum))
            }
        }

        self.texels = texels
    }

    // MARK: - Methods(static)

    /// Step `step` of `steps` evenly spaced values over `range`.
    private static func value(in range: ClosedRange<Float>, step: Int, of steps: Int) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * Float(step) / Float(steps - 1)
    }

    /// Nearest of `steps` evenly spaced steps for `value` in `range`, clamped to the range.
    private static func index(of value: Float, in range: ClosedRange<Float>, steps: Int) -> Int {
        let share = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        let index = Int((share * Float(steps - 1)).rounded())

        return min(max(index, 0), steps - 1)
    }

    /// Interference colour of one texel: the Airy reflectance per wavelength, weighted by the spectrum,
    /// relative to the incoherent average.
    ///
    /// - Parameters:
    ///   - thickness: Film thickness in nanometres.
    ///   - cosine: Cosine of the angle of incidence, in air.
    ///   - spectrum: Output of `makeSpectrum()`.
    private static func color(
        thickness: Float,
        cosine: Float,
        spectrum: [(wavelength: Float, weight: SIMD3<Float>)]
    ) -> SIMD3<Float> {
        // Snell's law gives the angle inside the film.
        let sineInside = (1 - cosine * cosine).squareRoot() / filmIndex
        let cosineInside = (1 - sineInside * sineInside).squareRoot()

        let perpendicular = (cosine - filmIndex * cosineInside) / (cosine + filmIndex * cosineInside)
        let parallel = (filmIndex * cosine - cosineInside) / (filmIndex * cosine + cosineInside)
        let reflectances = SIMD2(perpendicular * perpendicular, parallel * parallel)
        // Airy function of a lossless film between two equal media: R = F sin²(δ/2) / (1 + F sin²(δ/2)),
        // with the coefficient of finesse F = 4r / (1 − r)². Born & Wolf, Principles of Optics, §7.6.
        let finesse = 4 * reflectances / ((1 - reflectances) * (1 - reflectances))
        // Average over the phase: what a film too thick for interference reflects. Both polarizations
        // count equally for unpolarised daylight.
        let incoherent = simd_reduce_add(2 * reflectances / (1 + reflectances)) / 2

        var color = SIMD3<Float>.zero

        for sample in spectrum {
            let halfPhase = 2 * Float.pi * filmIndex * thickness * cosineInside / sample.wavelength
            let sineSquared = sin(halfPhase) * sin(halfPhase)
            let airy = finesse * sineSquared / (1 + finesse * sineSquared)

            // Mean of the two polarizations, relative to the incoherent average.
            color += sample.weight * (simd_reduce_add(airy) / 2 / incoherent)
        }

        return simd_max(color, .zero)
    }

    /// Linear sRGB weight of every wavelength, normalised so a flat spectrum is white.
    private static func makeSpectrum() -> [(wavelength: Float, weight: SIMD3<Float>)] {
        let samples = daylight.enumerated().map { index, power in
            let wavelength = Constants.firstWavelength + Float(index) * Constants.wavelengthStep

            return (wavelength: wavelength, weight: Constants.xyzToLinearSRGB * (power * colorMatching(wavelength)))
        }

        let white = samples.reduce(into: SIMD3<Float>.zero) { total, sample in
            total += sample.weight
        }

        return samples.map { sample in
            (wavelength: sample.wavelength, weight: sample.weight / white)
        }
    }

    /// Multi-lobe Gaussian fit of the CIE 1931 2° colour matching functions: how strongly the eye's
    /// X, Y and Z responses see each wavelength. Wyman, Sloan and Shirley, "Simple Analytic
    /// Approximations to the CIE XYZ Color Matching Functions", JCGT 2013:
    /// https://jcgt.org/published/0002/02/01/
    private static func colorMatching(_ wavelength: Float) -> SIMD3<Float> {
        func response(_ lobes: [Lobe]) -> Float {
            lobes.reduce(0) { total, lobe in
                total + lobe.value(at: wavelength)
            }
        }

        return SIMD3(response(Constants.xLobes), response(Constants.yLobes), response(Constants.zLobes))
    }

    // MARK: - Methods(public)

    /// Nearest texel for a thickness in nanometres and the cosine of the viewing angle.
    func color(thickness: Float, cosine: Float) -> SIMD3<Float> {
        let column = Self.index(of: thickness, in: Self.thicknessRange, steps: Self.width)
        let row = Self.index(of: cosine, in: Self.cosineRange, steps: Self.height)

        return texels[row * Self.width + column]
    }
}
