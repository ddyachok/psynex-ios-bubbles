//
//  FilmTableImage.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import CoreGraphics
import Foundation

/// Turns the thin-film table into the texture the shader samples.
nonisolated enum FilmTableImage {
    // MARK: - Nested Types

    /// The sRGB transfer function, IEC 61966-2-1:
    /// https://en.wikipedia.org/wiki/SRGB#Transfer_function_(%22gamma%22)
    private enum SRGB {
        static let linearLimit: Float = 0.0031308
        static let linearSlope: Float = 12.92
        static let scale: Float = 1.055
        static let gamma: Float = 2.4
        static let offset: Float = 0.055
    }

    // MARK: - Properties(static)

    private static let channels = 4
    private static let bitsPerHalf = 16

    // MARK: - Methods(static)

    /// Builds the thin-film table off the main actor and packs it into a half-float RGBA image.
    ///
    /// Values are sRGB encoded in the extended range, because bright interference colours exceed one.
    ///
    /// - Returns: The texture, or `nil` when Core Graphics cannot create it.
    @concurrent
    static func make() async -> CGImage? {
        let table = ThinFilmTable()
        var pixels = [Float16]()
        pixels.reserveCapacity(table.texels.count * channels)

        for texel in table.texels {
            // Stored display encoded, in an extended range because bright colours exceed one.
            pixels.append(Float16(encoded(texel.x)))
            pixels.append(Float16(encoded(texel.y)))
            pixels.append(Float16(encoded(texel.z)))
            pixels.append(1)
        }

        let data = pixels.withUnsafeBytes { bytes in
            Data(bytes)
        }
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
            .union([.floatComponents, .byteOrder16Little])

        guard let provider = CGDataProvider(data: data as CFData) else {
            return nil
        }

        guard let colorSpace = CGColorSpace(name: CGColorSpace.extendedSRGB) else {
            return nil
        }

        return CGImage(
            width: ThinFilmTable.width,
            height: ThinFilmTable.height,
            bitsPerComponent: bitsPerHalf,
            bitsPerPixel: bitsPerHalf * channels,
            bytesPerRow: ThinFilmTable.width * channels * MemoryLayout<Float16>.size,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    /// The sRGB transfer function, IEC 61966-2-1: linear light in, display-encoded value out.
    static func encoded(_ value: Float) -> Float {
        guard value > SRGB.linearLimit else {
            return value * SRGB.linearSlope
        }

        return SRGB.scale * pow(value, 1 / SRGB.gamma) - SRGB.offset
    }
}
