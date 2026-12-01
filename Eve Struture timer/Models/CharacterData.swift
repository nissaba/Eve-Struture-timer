//
//  CharacterData.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-11.
//

import Foundation
import SwiftData

@Model
public final class CharacterData {

    /// The character's unique EVE Online ID (primary key).
    @Attribute(.unique)
    public var id: Int

    /// The character's name.
    public var name: String

    /// The character's corporation ID in EVE Online (optional).
    public var corporationID: Int?

    /// The character's corporation name (optional).
    public var corporationName: String?

    /// The character's alliance ID in EVE Online (optional).
    public var allianceID: Int?

    /// The character's alliance name (optional).
    public var allianceName: String?

    /// The URL to the character's portrait (optional).
    public var portraitURL: URL?

    /// When this account was added to the app.
    public var addedAt: Date

    /// Whether this character's EVE calendar events appear in the Calendar tab.
    public var isCalendarVisible: Bool

    /// Cached Station Manager / Director capability for structure features.
    public var hasStructureAccess: Bool

    @Relationship(deleteRule: .cascade, inverse: \ReinforcementTimeEvent.character)
    public var reinforcementTimeEvents: [ReinforcementTimeEvent] = []

    public init(
        id: Int,
        name: String,
        corporationID: Int? = nil,
        corporationName: String? = nil,
        allianceID: Int? = nil,
        allianceName: String? = nil,
        portraitURL: URL? = nil,
        addedAt: Date = Date(),
        isCalendarVisible: Bool = true,
        hasStructureAccess: Bool = false
    ) {
        self.id = id
        self.name = name
        self.corporationID = corporationID
        self.corporationName = corporationName
        self.allianceID = allianceID
        self.allianceName = allianceName
        self.portraitURL = portraitURL
        self.addedAt = addedAt
        self.isCalendarVisible = isCalendarVisible
        self.hasStructureAccess = hasStructureAccess
    }
}

/// UI-safe snapshot of a connected EVE character.
struct CharacterAccountSnapshot: Identifiable, Hashable {
    let id: Int
    let name: String
    let portraitURL: URL?
    let corporationID: Int?
    let isCalendarVisible: Bool
    let hasStructureAccess: Bool
}

enum EveImageServer {
    /// Public CDN portrait — no auth required.
    static func characterPortraitURL(characterId: Int, size: Int = 128) -> URL {
        URL(string: "https://images.evetech.net/characters/\(characterId)/portrait?size=\(size)")!
    }
}
