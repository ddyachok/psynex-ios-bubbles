//
//  PortraitRepository.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import UIKit

/// Decodes, crops and downscales the portraits off the main actor, so a frame only draws them.
nonisolated struct PortraitRepository: PortraitRepositoryProtocol {
    // MARK: - Nested Types

    /// A portrait and its place in the list, so the task group can restore the order.
    private typealias IndexedPortrait = (index: Int, image: CGImage?)

    private enum Constants {
        /// Height of the initials as a share of the circle.
        static let textShare = 0.36
        /// Opacity of the monogram tint, so a little of the bubble shows through.
        static let tintOpacity = 0.85
    }

    // MARK: - Properties(private)

    /// Backgrounds of the monograms, cycled through by person.
    private let tints: [ColorResource]

    /// Background of ``mark(_:pixelDiameter:)``.
    private let markTint: ColorResource

    // MARK: - Init

    /// The generated colour symbols belong to the main actor, so the caller passes them in.
    init(tints: [ColorResource], markTint: ColorResource) {
        self.tints = tints
        self.markTint = markTint
    }

    // MARK: - Methods(public)

    /// Renders all pictures in parallel and returns them in the order of `people`.
    func portraits(of people: [Person], pixelDiameter: Int) async -> [CGImage] {
        await withTaskGroup(of: IndexedPortrait.self) { group in
            for (index, person) in people.enumerated() {
                group.addTask {
                    let image = await portrait(of: person, index: index, pixelDiameter: pixelDiameter)

                    return (index, image)
                }
            }

            var images = [CGImage?](repeating: nil, count: people.count)

            for await (index, image) in group {
                images[index] = image
            }

            return images.compactMap(\.self)
        }
    }

    /// Renders a round mark with `text` on the mark tint, off the main actor.
    @concurrent
    func mark(_ text: String, pixelDiameter: Int) async -> CGImage? {
        monogram(text, tint: markTint, pixelDiameter: pixelDiameter)
    }

    // MARK: - Methods(private)

    /// The person's photo cropped to a circle, or their monogram when the asset is missing.
    @concurrent
    private func portrait(of person: Person, index: Int, pixelDiameter: Int) async -> CGImage? {
        guard let source = UIImage(named: person.portraitName) else {
            let tint = tints[index % tints.count]

            return monogram(person.initials, tint: tint, pixelDiameter: pixelDiameter)
        }

        return round(pixelDiameter: pixelDiameter) { bounds in
            // Aspect fill: the shorter side matches the circle.
            let scale = bounds.width / max(min(source.size.width, source.size.height), 1)
            let size = CGSize(width: source.size.width * scale, height: source.size.height * scale)

            source.draw(in: CGRect(
                x: bounds.midX - size.width / 2,
                y: bounds.midY - size.height / 2,
                width: size.width,
                height: size.height
            ))
        }
    }

    /// White initials on a tinted circle.
    private func monogram(_ text: String, tint: ColorResource, pixelDiameter: Int) -> CGImage? {
        round(pixelDiameter: pixelDiameter) { bounds in
            UIColor(resource: tint).withAlphaComponent(Constants.tintOpacity).setFill()
            UIRectFill(bounds)

            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: bounds.width * Constants.textShare, weight: .bold),
                .foregroundColor: UIColor.white
            ]
            
            let string = NSString(string: text)
            let size = string.size(withAttributes: attributes)
            let origin = CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)

            string.draw(at: origin, withAttributes: attributes)
        }
    }

    /// Renders `content` into a transparent square of `pixelDiameter` pixels at scale 1, clipped to a circle.
    private func round(pixelDiameter: Int, content: (CGRect) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false

        let bounds = CGRect(x: 0, y: 0, width: pixelDiameter, height: pixelDiameter)

        return UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
            UIBezierPath(ovalIn: bounds).addClip()
            content(bounds)
        }
        .cgImage
    }
}
