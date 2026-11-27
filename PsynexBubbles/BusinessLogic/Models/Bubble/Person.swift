//
//  Person.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Foundation

/// A fictional person shown inside a bubble. There are no names, only initials for the fallback.
nonisolated struct Person: Equatable, Sendable {
    /// Thirty-six people, one per portrait in the asset catalog, so no face appears twice.
    /// ``SceneLayout/bubbleCount`` never asks for more bubbles than this.
    static let catalog: [Self] = [
        "ОК", "ІМ", "АС", "НВ", "ТЛ", "ЮР", "МД", "ВП", "СГ", "ЛБ",
        "ДЖ", "КЗ", "ЄТ", "РН", "ПО", "БА", "ГК", "ФШ", "ХМ", "ЧІ",
        "ЗС", "ЖД", "УВ", "ЩЛ", "ЦР", "АН", "ОП", "ІГ", "МК", "ТС",
        "НД", "СВ", "КА", "ЛМ", "ВЮ", "ДО"
    ]
    .enumerated()
    .map { index, initials in
        let number = (index + 1).formatted(.number.precision(.integerLength(2)))

        return Self(initials: initials, portraitName: "portrait-\(number)-image")
    }

    /// Two Cyrillic letters drawn on the monogram when the portrait is missing.
    var initials: String
    /// Asset catalog name of the portrait, `portrait-NN-image`.
    var portraitName: String
}
